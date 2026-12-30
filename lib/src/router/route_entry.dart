import '../core/value_formatter.dart';
import '../core/ui_utils.dart';
import 'route_details.dart';

/// What happened to a route.
enum RouteEventType { push, pop, replace, remove }

/// One route event (and, for pushes / replaces, the route living on the stack).
class RouteEntry {
  RouteEntry({
    required this.id,
    required this.navigator,
    required this.type,
    required this.name,
    required this.timestamp,
    required this.depth,
    this.isCurrent = false,
    this.location,
    this.source = RouteSource.navigator,
    this.pathParams = const <String, String>{},
    this.queryParams = const <String, String>{},
    this.paramTypes = const <String, String>{},
    this.arguments,
    this.extra,
    this.previousName,
    this.routeType,
    RouteLazyValues? lazy,
  }) : _lazy = lazy ?? RouteLazyValues(arguments, extra);

  final int id;

  /// Name of the observer / Navigator that reported it (`root` by default).
  final String navigator;
  final RouteEventType type;

  /// Route name or path template; falls back to the route class.
  final String name;
  final DateTime timestamp;

  /// Position in the stack (0 = bottom). Entries of the live stack are kept
  /// up to date by the store; history events keep the depth they had.
  int depth;

  /// Whether this route is the top of the live stack right now. Updated by the
  /// store as navigation continues.
  bool isCurrent;

  /// Full path / URI as navigated, when known.
  final String? location;
  final RouteSource source;
  final Map<String, String> pathParams;
  final Map<String, String> queryParams;

  /// Type label per param key when it is not `String`.
  final Map<String, String> paramTypes;

  /// Navigator `arguments` (or auto_route typed args).
  final Object? arguments;

  /// go_router `extra`.
  final Object? extra;

  /// Only the references above are stored at push time. Formatting happens on
  /// first access and is shared by every copy of this entry.
  final RouteLazyValues _lazy;

  /// [arguments] / [extra] resolved by [DevtoolsValueFormatter] (JSON, enum
  /// name, `toString()`...), with the runtime type and opaque-type info.
  FormattedValue? get argumentsValue => _lazy.arguments;
  FormattedValue? get extraValue => _lazy.extra;

  /// Display text of [arguments] / [extra].
  String? get argumentsText => argumentsValue?.text;
  String? get extraText => extraValue?.text;

  /// The route that was below / replaced by this one.
  final String? previousName;

  /// Runtime type of the route, e.g. `MaterialPageRoute<void>`.
  final String? routeType;

  /// Path or URI to show: [location], else [name].
  String get path => location ?? name;

  bool get hasParams => pathParams.isNotEmpty || queryParams.isNotEmpty;
  bool get hasValues => hasParams || argumentsText != null || extraText != null;

  /// Short single-line summary of the params, e.g. `id=42  ?tab=posts`.
  String get paramsSummary => <String>[
    for (final p in pathParams.entries) '${p.key}=${p.value}',
    for (final p in queryParams.entries) '?${p.key}=${p.value}',
  ].join('  ');

  /// Lower-case text matched by the history search: name, location, params
  /// (keys and values), arguments, extra and the previous route.
  String get searchText => _lazy.search ??= _buildSearchText();

  String _buildSearchText() => <String>[
    name,
    ?location,
    for (final e in pathParams.entries) '${e.key}=${e.value}',
    for (final e in queryParams.entries) '${e.key}=${e.value}',
    ?argumentsText,
    ?extraText,
    ?previousName,
    type.name,
  ].join('\n').toLowerCase();

  RouteEntry copyWith({
    int? id,
    RouteEventType? type,
    DateTime? timestamp,
    int? depth,
    bool? isCurrent,
    String? previousName,
  }) => RouteEntry(
    id: id ?? this.id,
    navigator: navigator,
    type: type ?? this.type,
    name: name,
    timestamp: timestamp ?? this.timestamp,
    depth: depth ?? this.depth,
    isCurrent: isCurrent ?? this.isCurrent,
    location: location,
    source: source,
    pathParams: pathParams,
    queryParams: queryParams,
    paramTypes: paramTypes,
    arguments: arguments,
    extra: extra,
    previousName: previousName ?? this.previousName,
    routeType: routeType,
    lazy: _lazy,
  );

  /// Plain-text dump for the clipboard.
  String toText() {
    final b = StringBuffer()
      ..writeln('Route: $name')
      ..writeln('Event: ${type.name}');
    if (location != null) b.writeln('Location: $location');
    b
      ..writeln('Depth: $depth')
      ..writeln('Time: ${timestamp.toIso8601String()}')
      ..writeln('Navigator: $navigator')
      ..writeln('Source: ${source.name}');
    if (routeType != null) b.writeln('Route type: $routeType');
    if (previousName != null) b.writeln('Previous: $previousName');
    if (pathParams.isNotEmpty) {
      b.writeln('Path params:');
      for (final e in pathParams.entries) {
        b.writeln('  ${e.key}: ${e.value}');
      }
    }
    if (queryParams.isNotEmpty) {
      b.writeln('Query params:');
      for (final e in queryParams.entries) {
        b.writeln('  ${e.key}: ${e.value}');
      }
    }
    if (argumentsText != null) b.writeln('Arguments:\n$argumentsText');
    if (extraText != null) b.writeln('Extra:\n$extraText');
    return b.toString().trimRight();
  }

  @override
  String toString() =>
      'RouteEntry(${type.name} $name depth=$depth at ${UiUtils.formatTime(timestamp)})';
}

/// Formatted arguments / extra, computed once on demand.
/// Not exported: shared cache of an entry and its copies.
class RouteLazyValues {
  RouteLazyValues(this._arguments, this._extra);

  final Object? _arguments;
  final Object? _extra;
  FormattedValue? _args;
  FormattedValue? _ext;
  bool _argsDone = false;
  bool _extDone = false;

  /// Lower-case search text (set by the entry; same for all copies).
  String? search;

  FormattedValue? get arguments {
    if (!_argsDone) {
      _argsDone = true;
      _args = _arguments == null ? null : DevtoolsValueFormatter.format(_arguments);
    }
    return _args;
  }

  FormattedValue? get extra {
    if (!_extDone) {
      _extDone = true;
      _ext = _extra == null ? null : DevtoolsValueFormatter.format(_extra);
    }
    return _ext;
  }
}
