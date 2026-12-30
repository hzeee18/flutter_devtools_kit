import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart' show SemanticsBinding, SemanticsHandle;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/devtools.dart';
import '../core/devtools_config.dart';
import 'core/xray_id_rules.dart';
import 'core/xray_selection.dart';
import 'xray_models.dart';
import 'xray_scanner.dart';

/// Outcome of "show on screen".
enum XrayLocateStatus {
  /// On screen: draw the highlight at the bounds.
  found,

  /// Built but out of view and it could not be scrolled into view.
  offScreen,

  /// No longer in the app (rebuilt away, route changed).
  gone,

  /// Behind an open dialog / sheet / menu / drawer.
  covered,

  /// Its element was destroyed because it scrolled out of a lazy list, but the
  /// page is still the same: scrolling back brings it (and the highlight) back.
  scrolledOut,
}

/// What the locate overlay shows.
@immutable
class XrayLocateState {
  const XrayLocateState({
    required this.node,
    required this.status,
    this.scrolled = false,
    this.viewport,
  });

  /// The node with freshly resolved bounds (the old one when gone).
  final XrayNode node;
  final XrayLocateStatus status;

  /// True when the widget had to be scrolled into view first.
  final bool scrolled;

  final Size? viewport;

  /// Bounds to draw: the node's, clipped to the viewport. Null unless found.
  Rect? get bounds {
    if (status != XrayLocateStatus.found) return null;
    final v = viewport;
    final b = node.visibleBounds ?? node.bounds;
    if (v == null) return b;
    final clipped = b.intersect(Offset.zero & v);
    return clipped.isEmpty ? null : clipped;
  }
}

/// State holder for Xray: scan result, badge overlay toggle, selection.
class XrayController extends ChangeNotifier {
  XrayController({XrayConfig config = const XrayConfig()}) : _config = config {
    _showBadges = config.showBadgesInitially;
  }

  XrayConfig _config;
  bool _showBadges = false;
  XrayScanResult _result = XrayScanResult.empty();
  XrayNode? _selected;
  XrayFilter _filter = XrayFilter.all;
  String _query = '';
  String? _lastCopied;
  bool _showAllWidgets = false;
  // Widgets picked for generation, by XrayPick.key, in pick order. Snapshots:
  // they survive rescans and navigation.
  final Map<String, XrayPick> _picks = <String, XrayPick>{};
  // Ids typed by hand, by XrayPick.key (stable across rescans and navigation).
  final Map<String, String> _customIds = <String, String>{};
  // Template picked on the Xray page; wins over XrayConfig.namingTemplate.
  String? _runtimeTemplate;
  XrayLocateState? _locate;
  int _locateToken = 0;
  Timer? _timer;
  Timer? _toastTimer;

  // --- Settling -----------------------------------------------------------
  // After a navigation (or any structural change) the layout is in motion: a
  // route transition slides pages around, covered routes keep stale geometry.
  // While `_settling` nothing is painted; one scan per frame runs until two
  // consecutive scans agree (the geometry stopped moving), then it is shown.
  bool _settling = false;
  bool _scanScheduled = false;
  XrayScanResult? _pending;
  int _settleFrames = 0;

  /// Frames to wait for a stable layout before showing the result anyway.
  static const int _maxSettleFrames = 60;

  /// True while badges are hidden because the layout is still moving.
  bool get isSettling => _settling;

  BuildContext? Function()? _rootProvider;
  RenderObject? Function()? _spaceProvider;
  Size? Function()? _viewportProvider;
  EdgeInsets Function()? _safeProvider;

  XrayConfig get config => _config;
  bool get showBadges => _showBadges;
  XrayScanResult get result => _result;
  XrayNode? get selected => _selected;
  XrayFilter get filter => _filter;
  String get query => _query;

  /// Whether every non-plumbing widget (`Text` included) is listed, not just
  /// the actionable ones. Needed to pick a `Text` for generation.
  bool get showAllWidgets => _showAllWidgets;

  /// Widgets picked for generation, in pick order.
  List<XrayPick> get picks => List<XrayPick>.unmodifiable(_picks.values);
  int get pickCount => _picks.length;

  /// Whether [node] is picked.
  bool isPicked(XrayNode node) => _picks.containsKey(node.toPick().key);

  /// Picks [node] for generation (any widget, not only the default targets).
  void pick(XrayNode node) {
    final p = node.toPick();
    _picks[p.key] = p;
    notifyListeners();
  }

  void unpick(XrayNode node) {
    if (_picks.remove(node.toPick().key) != null) notifyListeners();
  }

  void togglePick(XrayNode node) => isPicked(node) ? unpick(node) : pick(node);

  void clearPicks() {
    if (_picks.isEmpty) return;
    _picks.clear();
    notifyListeners();
  }

  /// The picked widgets as the export document.
  XraySelectionDocument buildSelection({DateTime? now}) =>
      XraySelectionDocument.from(_picks.values, now: now ?? DateTime.now());

  /// The export JSON text.
  String exportSelection({DateTime? now}) => buildSelection(now: now).toJsonString();

  // --- Custom ids ---------------------------------------------------------

  /// Hand-typed id of [node], or null.
  String? customIdOf(XrayNode node) => _customIds[node.toPick().key];

  /// Ids that a custom id for [node] could clash with: every other widget in
  /// the scan and every other widget in the selection.
  Set<String> takenIdsFor(XrayNode node) {
    final key = node.toPick().key;
    return <String>{
      for (final n in _result.nodes)
        if (n.toPick().key != key) n.primaryId,
      for (final e in _picks.entries)
        if (e.key != key) e.value.id,
    };
  }

  /// Checks [text] as a custom id of [node] (what the editor shows as you type).
  XrayIdCheck checkCustomId(XrayNode node, String text) =>
      XrayIdRules.check(text, taken: takenIdsFor(node));

  /// Sets the custom id of [node]. Invalid ids are refused (returned check has
  /// a problem). The id sticks across rescans and navigation and is what the
  /// export contains. Typing the current suggestion clears the override.
  XrayIdCheck setCustomId(XrayNode node, String text) {
    final check = checkCustomId(node, text);
    if (!check.isValid || !node.canRename) return check;
    final id = text.trim();
    final key = node.toPick().key;
    if (id == node.suggestedId) {
      _customIds.remove(key);
    } else {
      _customIds[key] = id;
    }
    _afterIdChange();
    return check;
  }

  /// Drops the custom id of [node]: back to the suggestion.
  void resetCustomId(XrayNode node) {
    if (_customIds.remove(node.toPick().key) == null) return;
    _afterIdChange();
  }

  XrayScanResult _withCustomIds(XrayScanResult r) {
    if (_customIds.isEmpty && !r.nodes.any((n) => n.customId != null)) return r;
    return XrayScanResult(
      scannedAt: r.scannedAt,
      nodes: <XrayNode>[
        for (final n in r.nodes) n.hasId ? n : n.withCustomId(_customIds[n.toPick().key]),
      ],
    );
  }

  void _afterIdChange() {
    _result = _withCustomIds(_result);
    if (_selected != null) {
      _selected = _result.nodes.where((n) => n.uid == _selected!.uid).firstOrNull;
    }
    _refreshPicks();
    notifyListeners();
  }

  // Picks are snapshots: re-read the id of every picked widget that is still
  // in the scan (after a rename, a reset or a template change).
  void _refreshPicks() {
    for (final key in _picks.keys.toList()) {
      final p = _picks[key]!;
      final node = _result.nodes.where((n) => n.toPick().key == key).firstOrNull;
      final id = node?.primaryId ?? _customIds[key];
      if (id != null && id != p.id) _picks[key] = p.withId(id);
    }
  }

  // --- Naming template ----------------------------------------------------

  /// Template in force: the one set on the Xray page, else `XrayConfig`.
  String get namingTemplate => _runtimeTemplate ?? _config.namingTemplate;

  /// Whether the template was changed on the Xray page.
  bool get hasRuntimeTemplate => _runtimeTemplate != null;

  /// Changes the template now: suggested ids are rebuilt, ids typed by hand are
  /// kept. An empty [template] means the default.
  void setNamingTemplate(String template) {
    final t = template.trim();
    _runtimeTemplate = (t.isEmpty || t == _config.namingTemplate) ? null : t;
    _afterTemplateChange();
  }

  /// Back to `XrayConfig.namingTemplate`.
  void resetNamingTemplate() {
    if (_runtimeTemplate == null) return;
    _runtimeTemplate = null;
    _afterTemplateChange();
  }

  void _afterTemplateChange() {
    if (isAttached) {
      final next = _scanNow();
      if (next != null) {
        _settling = false;
        _pending = null;
        _result = next;
        if (_selected != null) {
          _selected = _result.nodes.where((n) => n.uid == _selected!.uid).firstOrNull;
        }
      }
    }
    _refreshPicks();
    notifyListeners();
  }

  // --- Locate on screen ---------------------------------------------------

  /// The widget being highlighted on the live app, or null.
  XrayLocateState? get locating => _locate;

  /// Re-resolves [node] on the live app once and, when it can be drawn, starts
  /// highlighting it. A widget that is built but scrolled out is scrolled into
  /// view first. Never draws stale bounds: gone, covered and unreachable
  /// widgets end in a status the overlay explains.
  Future<XrayLocateState> locate(XrayNode node) async {
    final token = ++_locateToken;
    XrayLocateState done(XrayLocateStatus status, XrayNode? fresh, {bool scrolled = false}) {
      final st = XrayLocateState(
        node: fresh ?? node,
        status: status,
        scrolled: scrolled,
        viewport: _viewportProvider?.call(),
      );
      if (token == _locateToken) {
        _locate = st;
        notifyListeners();
      }
      return st;
    }

    var el = node.element?.target;
    if (el == null || !el.mounted) {
      // Destroyed: maybe rebuilt under a new element, maybe scrolled out of a
      // lazy list, maybe really gone.
      final rebound = _rebind(node);
      if (rebound != null) {
        node = rebound;
        el = node.element?.target;
      }
      if (el == null || !el.mounted) {
        return done(
          _scrolledAway(node) ? XrayLocateStatus.scrolledOut : XrayLocateStatus.gone,
          null,
        );
      }
    }
    var fresh = _freshNode(el);
    if (fresh == null) return done(XrayLocateStatus.gone, null);
    if (fresh.covered) return done(XrayLocateStatus.covered, fresh);
    var scrolled = false;
    if (!fresh.onScreen) {
      try {
        if (Scrollable.maybeOf(el) != null) {
          await Scrollable.ensureVisible(
            el,
            alignment: 0.5,
            duration: _config.locateScrollDuration,
            curve: Curves.easeOutCubic,
          );
          await SchedulerBinding.instance.endOfFrame;
        }
      } catch (_) {
        // fall through: re-measured below
      }
      if (token != _locateToken) return done(XrayLocateStatus.gone, null);
      if (!el.mounted) return done(XrayLocateStatus.gone, null);
      fresh = _freshNode(el);
      if (fresh == null) return done(XrayLocateStatus.gone, null);
      if (fresh.covered) return done(XrayLocateStatus.covered, fresh);
      if (!fresh.onScreen) return done(XrayLocateStatus.offScreen, fresh);
      scrolled = true;
    }
    return done(XrayLocateStatus.found, fresh, scrolled: scrolled);
  }

  // The live twin of a destroyed [node]: same creation location, and for rows of
  // a list the one that sits at the same scroll offset.
  XrayNode? _rebind(XrayNode node) {
    final scan = _scanNow();
    if (scan == null) return null;
    final key = node.toPick().key;
    final same = scan.nodes.where((n) => n.toPick().key == key).toList();
    if (same.isEmpty) return null;
    final at = node.revealOffset;
    if (at != null) {
      final near = same.where((n) => n.revealOffset != null && (n.revealOffset! - at).abs() < 2);
      return near.firstOrNull;
    }
    return same.length == 1 ? same.first : null;
  }

  // Not built any more, but only because the list scrolled: the page is the
  // same one (a node of the same screen is still on it) and the scrollable that
  // held it is still there.
  bool _scrolledAway(XrayNode node) {
    final sc = node.scrollable?.target;
    if (sc == null || !sc.mounted || node.revealOffset == null) return false;
    final scan = _scanNow();
    if (scan == null) return false;
    return scan.nodes.any((n) => n.screenName == node.screenName);
  }

  /// Scrolls the list that held [node] to where it was, then locates it. Only
  /// possible while that scrollable is still on screen; otherwise this just
  /// reports what [locate] reports.
  Future<XrayLocateState> scrollToAndLocate(XrayNode node) async {
    final sc = node.scrollable?.target;
    final target = node.revealOffset;
    if (sc != null && sc.mounted && target != null) {
      try {
        final pos = sc.position;
        await pos.animateTo(
          target.clamp(pos.minScrollExtent, pos.maxScrollExtent),
          duration: _config.locateScrollDuration,
          curve: Curves.easeOutCubic,
        );
        await SchedulerBinding.instance.endOfFrame;
      } catch (_) {
        // fall through: locate reports what it finds
      }
    }
    return locate(node);
  }

  // One scan, no publish: the node for [el] with current bounds and state.
  XrayNode? _freshNode(Element el) {
    final scan = _scanNow();
    if (scan == null) return null;
    return scan.nodes.where((n) => identical(n.element?.target, el)).firstOrNull;
  }

  /// Ends the highlight.
  void clearLocate() {
    _locateToken++;
    if (_locate == null) return;
    _locate = null;
    notifyListeners();
  }

  /// Last copied id, cleared automatically after a short time.
  String? get lastCopied => _lastCopied;

  void configure(XrayConfig config) {
    _config = config;
    _syncTimer();
  }

  /// Wires the scan source. Called by the overlay wrapper.
  void attach({
    required BuildContext? Function() root,
    required RenderObject? Function() space,
    required Size? Function() viewport,
    EdgeInsets Function()? safeInsets,
  }) {
    _safeProvider = safeInsets;
    _rootProvider = root;
    _spaceProvider = space;
    _viewportProvider = viewport;
    _syncTimer();
  }

  void detach() {
    _releaseSemantics();
    _locate = null;
    _locateToken++;
    _settling = false;
    _pending = null;
    _rootProvider = null;
    _spaceProvider = null;
    _viewportProvider = null;
    _safeProvider = null;
    _timer?.cancel();
    _timer = null;
  }

  bool get isAttached => _rootProvider != null;

  /// Scans the wrapped app now and shows the result (user initiated: toggling
  /// the badges on, the Rescan button).
  void rescan() {
    final next = _scanNow();
    if (next == null) return;
    _settling = false;
    _pending = null;
    _publish(next);
  }

  // Flutter only builds its accessibility tree when something asks for it. Xray
  // asks while it is in use, to read accessibility labels (the locator for
  // widgets that cannot take an id). Released on detach / reset.
  SemanticsHandle? _semantics;

  void _ensureSemantics() {
    if (_semantics != null) return;
    try {
      _semantics = SemanticsBinding.instance.ensureSemantics();
      // The tree appears with the next frame: rescan once it is there.
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (_semantics != null && isAttached && _locate == null) rescan();
      });
      SchedulerBinding.instance.scheduleFrame();
    } catch (_) {
      _semantics = null;
    }
  }

  void _releaseSemantics() {
    _semantics?.dispose();
    _semantics = null;
  }

  XrayScanResult? _scanNow() {
    final root = _rootProvider?.call();
    if (root == null) return null;
    _ensureSemantics();
    // Everything built is inventoried (below-the-fold widgets of a scroll view
    // included, flagged `onScreen: false`); the badge layer draws on-screen only.
    final scan = XrayScanner(config: _config.copyWith(namingTemplate: namingTemplate)).scan(
      root,
      viewport: _viewportProvider?.call(),
      safeInsets: _safeProvider?.call() ?? EdgeInsets.zero,
      coordinateSpace: _spaceProvider?.call(),
      routeName: (routeNameProvider ?? _routerRouteName)(),
      includeOffscreen: true,
      includeAllWidgets: _showAllWidgets,
    );
    return _withCustomIds(scan);
  }

  /// Overrides where the current route name comes from (defaults to the
  /// `DevtoolsNavigatorObserver` data in `Devtools.router`).
  String? Function()? routeNameProvider;

  static String? _routerRouteName() {
    try {
      final r = Devtools.router;
      if (!r.observerInstalled) return null;
      final cur = r.current;
      // Unnamed routes fall back to their class name: not a screen name.
      if (cur == null || cur.name == cur.routeType) return null;
      return cur.name;
    } catch (_) {
      return null;
    }
  }

  void _publish(XrayScanResult next) {
    if (_sameNodes(_result, next)) return;
    _result = next;
    if (_selected != null) {
      _selected = next.nodes.where((n) => n.uid == _selected!.uid).firstOrNull;
    }
    notifyListeners();
  }

  /// The navigation stack changed (called by `DevtoolsNavigatorObserver`, and
  /// by the periodic scan when it sees the widget set change): drop the badges
  /// now and show them again once the layout has stopped moving. Never shows a
  /// previous page's rectangles.
  void markStale() {
    // A highlight drawn before the navigation would sit on the wrong page.
    if (_locate != null) clearLocate();
    if (!_showBadges || !isAttached) return;
    _settling = true;
    _pending = null;
    _settleFrames = 0;
    if (_result.nodes.isNotEmpty) {
      _result = XrayScanResult.empty();
      _selected = null;
      notifyListeners();
    }
    _scheduleScan();
  }

  /// Layout may have changed without a navigation (scrolling, rotation, resize,
  /// keyboard): rescan once on the next frame. Cheap to call repeatedly.
  void markDirty() {
    if (!_showBadges || !isAttached) return;
    _scheduleScan();
  }

  void _scheduleScan() {
    if (_scanScheduled) return;
    _scanScheduled = true;
    try {
      final binding = SchedulerBinding.instance;
      binding.addPostFrameCallback((_) {
        _scanScheduled = false;
        _frameScan();
      });
      binding.scheduleFrame();
    } catch (_) {
      _scanScheduled = false; // no binding: the periodic timer still works
    }
  }

  void _frameScan() {
    if (!_showBadges || !isAttached) return;
    final next = _scanNow();
    if (next == null) return;
    if (!_settling) {
      _publish(next);
      return;
    }
    final pending = _pending;
    _pending = next;
    _settleFrames++;
    final stable = pending != null && _sameNodes(pending, next);
    if (stable || _settleFrames >= _maxSettleFrames) {
      _settling = false;
      _pending = null;
      _publish(next);
    } else {
      _scheduleScan();
    }
  }

  /// Periodic scan (catches changes nobody signalled). A changed *set* of
  /// widgets means pages came or went: settle before painting; mere movement
  /// (a scroll, an animation) just updates the rectangles.
  void _tick() {
    if (_settling) return; // the per-frame scans own the result meanwhile
    final next = _scanNow();
    if (next == null) return;
    if (_sameWidgets(_result, next)) {
      _publish(next);
    } else if (_result.nodes.isEmpty) {
      _publish(next); // first result after toggling on / an empty screen
    } else {
      markStale();
    }
  }

  void setShowBadges(bool value) {
    if (_showBadges == value) return;
    _showBadges = value;
    if (value) rescan();
    if (!value) {
      _selected = null;
      _settling = false;
      _pending = null;
    }
    _syncTimer();
    notifyListeners();
  }

  void toggleBadges() => setShowBadges(!_showBadges);

  void select(XrayNode? node) {
    _selected = node;
    notifyListeners();
  }

  void setShowAllWidgets(bool value) {
    if (_showAllWidgets == value) return;
    _showAllWidgets = value;
    notifyListeners();
    if (isAttached) rescan();
  }

  void setFilter(XrayFilter f) {
    _filter = f;
    notifyListeners();
  }

  void setQuery(String q) {
    _query = q;
    notifyListeners();
  }

  List<XrayNode> get visibleNodes => _result.filtered(_filter, _query);

  /// Copies [id] to the clipboard and shows a short confirmation.
  Future<void> copyId(String id) async {
    await Clipboard.setData(ClipboardData(text: id));
    _lastCopied = id;
    notifyListeners();
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 2), () {
      _lastCopied = null;
      notifyListeners();
    });
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    final interval = _config.autoRescanInterval;
    if (_showBadges && interval != null && isAttached) {
      _timer = Timer.periodic(interval, (_) => _tick());
    }
  }

  static bool _sameWidgets(XrayScanResult a, XrayScanResult b) {
    if (a.nodes.length != b.nodes.length) return false;
    for (var i = 0; i < a.nodes.length; i++) {
      if (a.nodes[i].uid != b.nodes[i].uid) return false;
    }
    return true;
  }

  static bool _sameNodes(XrayScanResult a, XrayScanResult b) {
    if (a.nodes.length != b.nodes.length) return false;
    for (var i = 0; i < a.nodes.length; i++) {
      final x = a.nodes[i];
      final y = b.nodes[i];
      if (x.uid != y.uid ||
          x.bounds != y.bounds ||
          x.visibleBounds != y.visibleBounds ||
          x.primaryId != y.primaryId) {
        return false;
      }
    }
    return true;
  }

  /// Back to defaults (used by `Devtools.reset`).
  void reset() {
    _timer?.cancel();
    _toastTimer?.cancel();
    _timer = null;
    _showBadges = false;
    _selected = null;
    _filter = XrayFilter.all;
    _query = '';
    _lastCopied = null;
    _showAllWidgets = false;
    _picks.clear();
    _customIds.clear();
    _runtimeTemplate = null;
    _locate = null;
    _locateToken++;
    _result = XrayScanResult.empty();
    _config = const XrayConfig();
    _releaseSemantics();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _toastTimer?.cancel();
    super.dispose();
  }
}
