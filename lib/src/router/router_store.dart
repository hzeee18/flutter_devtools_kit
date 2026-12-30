import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../core/devtools.dart';
import '../core/devtools_config.dart';
import '../core/ring_buffer.dart';
import 'route_details.dart';
import 'route_entry.dart';
import 'route_parser.dart';

class _Slot {
  _Slot(this.route, this.entry);
  final Route<dynamic> route;
  final RouteEntry entry;
}

/// Live navigation stack(s) plus a capped history of route events.
/// `DevtoolsNavigatorObserver` writes here.
class RouterStore extends ChangeNotifier {
  RouterStore({RouterInspectorConfig config = const RouterInspectorConfig()})
    : _config = config,
      _history = RingBuffer<RouteEntry>(config.maxHistory);

  RouterInspectorConfig _config;
  final RingBuffer<RouteEntry> _history;
  final Map<String, List<_Slot>> _stacks = <String, List<_Slot>>{};
  final Set<String> _observers = <String>{};
  int _nextId = 1;
  bool _notifyScheduled = false;

  RouterInspectorConfig get config => _config;

  /// Applies new settings (history is trimmed immediately).
  void configure(RouterInspectorConfig config) {
    _config = config;
    _history.capacity = config.maxHistory;
    _notify();
  }

  /// Whether at least one `DevtoolsNavigatorObserver` exists.
  bool get observerInstalled => _observers.isNotEmpty;

  /// Called by the observer so the UI can tell "not installed" from "empty".
  void registerObserver(String navigator) {
    if (!Devtools.enabled) return;
    if (_observers.add(navigator)) _notify();
  }

  /// Chronological history, oldest first.
  List<RouteEntry> get history => _history.toList();

  /// Live stacks by navigator name, bottom first.
  Map<String, List<RouteEntry>> get stacks => <String, List<RouteEntry>>{
    for (final e in _stacks.entries)
      if (e.value.isNotEmpty) e.key: List<RouteEntry>.unmodifiable(e.value.map((s) => s.entry)),
  };

  /// The stack of the first navigator that has routes (usually `root`).
  List<RouteEntry> get stack {
    final all = stacks;
    return all.isEmpty ? const <RouteEntry>[] : all.values.first;
  }

  /// Top of the primary stack.
  RouteEntry? get current => stack.isEmpty ? null : stack.last;

  int get length => _history.length;

  // --- Recording (called by the observer) ----------------------------------

  void didPush(String navigator, Route<dynamic> route, Route<dynamic>? previous) {
    if (!Devtools.enabled) return;
    final stack = _stackOf(navigator);
    // No previous route = the first route of a (new) Navigator. A Navigator
    // that was disposed (hot restart, test, logout) cannot tell us, so a fresh
    // start replaces whatever stack we still remember for this name.
    if (previous == null) stack.clear();
    final entry = _entryFor(
      navigator,
      route,
      RouteEventType.push,
      depth: stack.length,
      previous: previous,
    );
    stack.add(_Slot(route, entry.copyWith()));
    _commit(stack, entry);
  }

  void didPop(String navigator, Route<dynamic> route, Route<dynamic>? previous) {
    if (!Devtools.enabled) return;
    final stack = _stackOf(navigator);
    final i = _indexOf(stack, route);
    final base = i >= 0
        ? stack.removeAt(i).entry
        : _entryFor(navigator, route, RouteEventType.pop, depth: stack.length, previous: previous);
    final event = base.copyWith(
      id: _nextId++,
      depth: i >= 0 ? i : base.depth,
      type: RouteEventType.pop,
      timestamp: DateTime.now(),
      isCurrent: false,
      previousName: previous == null ? null : RouteParser.labelOf(previous),
    );
    _commit(stack, event);
  }

  void didReplace(String navigator, Route<dynamic>? newRoute, Route<dynamic>? oldRoute) {
    if (!Devtools.enabled) return;
    if (newRoute == null) return;
    final stack = _stackOf(navigator);
    final i = oldRoute == null ? -1 : _indexOf(stack, oldRoute);
    final entry = _entryFor(
      navigator,
      newRoute,
      RouteEventType.replace,
      depth: i >= 0 ? i : stack.length,
      previous: oldRoute,
    );
    if (i >= 0) {
      stack[i] = _Slot(newRoute, entry.copyWith());
    } else {
      stack.add(_Slot(newRoute, entry.copyWith()));
    }
    _commit(stack, entry);
  }

  void didRemove(String navigator, Route<dynamic> route, Route<dynamic>? previous) {
    if (!Devtools.enabled) return;
    final stack = _stackOf(navigator);
    final i = _indexOf(stack, route);
    final base = i >= 0
        ? stack.removeAt(i).entry
        : _entryFor(
            navigator,
            route,
            RouteEventType.remove,
            depth: stack.length,
            previous: previous,
          );
    final event = base.copyWith(
      id: _nextId++,
      depth: i >= 0 ? i : base.depth,
      type: RouteEventType.remove,
      timestamp: DateTime.now(),
      isCurrent: false,
      previousName: previous == null ? null : RouteParser.labelOf(previous),
    );
    _commit(stack, event);
  }

  // --- Maintenance ----------------------------------------------------------

  /// Forgets the history; the live stack is kept (it mirrors the Navigator).
  void clearHistory() {
    _history.clear();
    _notify();
  }

  /// Drops everything, including the observer registration. For tests.
  void reset() {
    _history.clear();
    _stacks.clear();
    _observers.clear();
    _nextId = 1;
    _notify();
  }

  // --- Internals ------------------------------------------------------------

  List<_Slot> _stackOf(String navigator) => _stacks.putIfAbsent(navigator, () => <_Slot>[]);

  static int _indexOf(List<_Slot> stack, Route<dynamic> route) {
    for (var i = stack.length - 1; i >= 0; i--) {
      if (identical(stack[i].route, route)) return i;
    }
    return -1;
  }

  RouteEntry _entryFor(
    String navigator,
    Route<dynamic> route,
    RouteEventType type, {
    required int depth,
    Route<dynamic>? previous,
  }) {
    final d = RouteParser.parse(route, extractor: _config.stateExtractor);
    return RouteEntry(
      id: _nextId++,
      navigator: navigator,
      type: type,
      name: d.name!,
      timestamp: DateTime.now(),
      depth: depth,
      location: d.location,
      source: d.source ?? RouteSource.navigator,
      pathParams: d.pathParams ?? const <String, String>{},
      queryParams: d.queryParams ?? const <String, String>{},
      paramTypes: d.paramTypes ?? const <String, String>{},
      arguments: d.arguments,
      extra: d.extra,
      previousName: previous == null ? null : RouteParser.labelOf(previous),
      routeType: route.runtimeType.toString(),
    );
  }

  void _commit(List<_Slot> stack, RouteEntry event) {
    // Stack entries are live copies: depth / isCurrent follow the stack, while
    // the history keeps what was true at the time of each event.
    for (var i = 0; i < stack.length; i++) {
      stack[i].entry
        ..depth = i
        ..isCurrent = i == stack.length - 1;
    }
    event.isCurrent =
        (event.type == RouteEventType.push || event.type == RouteEventType.replace) &&
        event.depth == stack.length - 1;
    _history.add(event);
    // Xray: the page changed, so its rectangles are stale until the layout settles.
    if (Devtools.xray.showBadges) Devtools.xray.markStale();
    _notify();
  }

  /// Navigator callbacks can fire in the middle of a build; defer then.
  void _notify() {
    SchedulerBinding? binding;
    try {
      binding = SchedulerBinding.instance;
    } catch (_) {
      binding = null; // no Flutter binding (plain Dart tests): notify directly
    }
    final phase = binding?.schedulerPhase;
    final safe =
        binding == null ||
        phase == SchedulerPhase.idle ||
        phase == SchedulerPhase.postFrameCallbacks;
    if (safe) {
      notifyListeners();
      return;
    }
    if (_notifyScheduled) return;
    _notifyScheduled = true;
    binding.addPostFrameCallback((_) {
      _notifyScheduled = false;
      notifyListeners();
    });
  }
}
