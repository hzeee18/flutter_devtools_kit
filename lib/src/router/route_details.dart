import 'package:flutter/widgets.dart';

import '../core/value_formatter.dart';

/// Where the parsed values of a route came from.
enum RouteSource {
  /// Plain Flutter `Navigator`: name + `settings.arguments`.
  navigator,

  /// go_router (inferred from the page, or extracted by the host hook).
  goRouter,

  /// auto_route (inferred from the page, or extracted by the host hook).
  autoRoute,

  /// A host supplied [RouteDetails] that could not be classified.
  custom,
}

/// Hook the host can give `RouterInspectorConfig.stateExtractor` to enrich a
/// route with data only the router package knows (full URI, path / query
/// params, `extra`, typed args).
///
/// Called when a route is pushed or replaced, with the new route. Return
/// `null` (or throw) to fall back to the built-in parsing. Fields that are
/// `null` in the result are filled from the built-in parsing.
typedef RouteStateExtractor = RouteDetails? Function(Route<dynamic> route);

/// Parsed values of a route. Every field is optional; whatever is `null` is
/// filled in by the kit.
@immutable
class RouteDetails {
  const RouteDetails({
    this.name,
    this.location,
    this.pathParams,
    this.queryParams,
    this.arguments,
    this.extra,
    this.source,
    this.paramTypes,
  });

  /// Route name (or path template such as `/users/:id`).
  final String? name;

  /// Full path / URI of the route as navigated, e.g. `/users/42?tab=posts`.
  final String? location;
  final Map<String, String>? pathParams;
  final Map<String, String>? queryParams;

  /// Navigator `arguments` or auto_route typed args.
  final Object? arguments;

  /// go_router `extra`.
  final Object? extra;
  final RouteSource? source;

  /// Type label of each param value by key (`int`, `bool`...). Params are kept
  /// as strings; this remembers what they were. Missing = `String`.
  final Map<String, String>? paramTypes;

  /// Best-effort extraction from a router "state" object **without importing
  /// the router package**. It reads well-known members dynamically and ignores
  /// anything missing, so it never throws.
  ///
  /// Understands:
  /// - go_router: `GoRouterState`, or
  ///   `router.routerDelegate.currentConfiguration` (`RouteMatchList`):
  ///   `uri`, `pathParameters`, `uri.queryParameters`, `extra`, `name`.
  /// - auto_route: `RouteData` (`router.current`), or an `AutoRoutePage`
  ///   (`route.settings`): `name`, `match` / `path`, `pathParams`,
  ///   `queryParams`, `args`.
  ///
  /// Returns `null` when nothing recognisable was found.
  static RouteDetails? fromState(Object? state) {
    if (state == null) return null;
    dynamic d = state;
    var source = RouteSource.custom;

    final routeData = _read<Object>(() => d.routeData);
    if (routeData != null) {
      d = routeData; // AutoRoutePage -> RouteData
      source = RouteSource.autoRoute;
    }

    final name = _read<String>(() => d.name);
    final uri = _read<Uri>(() => d.uri);
    final types = <String, String>{};
    final pathParams =
        _stringMap(_read<Object>(() => d.pathParameters), types) ??
        _stringMap(_read<Object>(() => d.pathParams), types);
    final queryParams =
        _stringMap(_read<Object>(() => d.queryParameters), types) ??
        _stringMap(_read<Object>(() => d.queryParams), types) ??
        (uri != null && uri.queryParameters.isNotEmpty ? uri.queryParameters : null);
    final location =
        uri?.toString() ??
        _read<String>(() => d.match) ??
        _read<String>(() => d.location) ??
        _read<String>(() => d.matchedLocation) ??
        _read<String>(() => d.fullPath) ??
        _read<String>(() => d.path);
    final args = _read<Object>(() => d.args) ?? _read<Object>(() => d.arguments);
    final extra = _read<Object>(() => d.extra);

    if (source == RouteSource.custom) {
      if (uri != null && pathParams != null) {
        source = RouteSource.goRouter;
      } else if (pathParams != null && _read<Object>(() => d.args) != null) {
        source = RouteSource.autoRoute;
      }
    }

    if (name == null &&
        location == null &&
        pathParams == null &&
        queryParams == null &&
        args == null &&
        extra == null) {
      return null;
    }
    return RouteDetails(
      name: name,
      location: location,
      pathParams: pathParams,
      queryParams: queryParams,
      arguments: args,
      extra: extra,
      source: source,
      paramTypes: types.isEmpty ? null : types,
    );
  }

  static T? _read<T extends Object>(Object? Function() read) {
    try {
      final v = read();
      return v is T ? v : null;
    } catch (_) {
      return null;
    }
  }

  /// Converts a map to `Map<String, String>` (values through
  /// `DevtoolsValueFormatter.inline`) and records each value's type in
  /// [types]; also unwraps auto_route's `Parameters.rawMap`.
  static Map<String, String>? _stringMap(Object? value, Map<String, String> types) {
    Object? v = value;
    if (v == null) return null;
    if (v is! Map) {
      v = _read<Object>(() => (value as dynamic).rawMap);
    }
    if (v is! Map) return null;
    final out = <String, String>{};
    for (final e in v.entries) {
      final key = '${e.key}';
      out[key] = DevtoolsValueFormatter.inline(e.value);
      final type = DevtoolsValueFormatter.typeLabel(e.value);
      if (type != 'String') types[key] = type;
    }
    return out;
  }
}
