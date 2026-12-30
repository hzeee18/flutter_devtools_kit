import 'package:flutter/widgets.dart';

import 'route_details.dart';

/// Turns a Flutter [Route] into [RouteDetails]. Pure and unit-testable.
///
/// Precedence, field by field: host hook > auto-detected router data
/// (auto_route page, go_router page heuristics) > plain Navigator parsing.
class RouteParser {
  const RouteParser._();

  /// Matches `:param` segments of a path template (`/users/:id`).
  static final RegExp _templateParam = RegExp(r'(?:^|/):([A-Za-z_][A-Za-z0-9_]*)');

  /// Human label of a route: its name, else its runtime type.
  static String labelOf(Route<dynamic> route) {
    final name = route.settings.name;
    if (name != null && name.isNotEmpty) return name;
    return route.runtimeType.toString();
  }

  static RouteDetails parse(Route<dynamic> route, {RouteStateExtractor? extractor}) {
    final settings = route.settings;
    final base = _fromSettings(settings);

    RouteDetails? hook;
    if (extractor != null) {
      try {
        hook = extractor(route);
      } catch (_) {
        hook = null; // a broken hook must never break navigation
      }
    }
    // Plain `Navigator.push` routes carry a bare RouteSettings: skip the
    // dynamic probing, which is only meaningful for router packages' pages.
    RouteDetails? detected;
    if (settings.runtimeType != RouteSettings) {
      try {
        detected = RouteDetails.fromState(settings);
      } catch (_) {
        detected = null;
      }
    }

    final layers = <RouteDetails?>[hook, detected, base];
    T? first<T extends Object>(T? Function(RouteDetails d) pick) {
      for (final l in layers) {
        if (l == null) continue;
        final v = pick(l);
        if (v != null) return v;
      }
      return null;
    }

    final name = first((d) => d.name != null && d.name!.isNotEmpty ? d.name : null);
    return RouteDetails(
      name: name ?? labelOf(route),
      location: first((d) => d.location),
      pathParams: first((d) => d.pathParams),
      queryParams: first((d) => d.queryParams),
      arguments: first((d) => d.arguments),
      extra: first((d) => d.extra),
      paramTypes: first((d) => d.paramTypes),
      source:
          hook?.source ??
          (detected != null && detected.source != RouteSource.custom
              ? detected.source
              : base.source),
    );
  }

  /// Plain Navigator parsing plus the go_router page heuristic: go_router
  /// names its pages after the path template and sets `arguments` to
  /// `{...pathParameters, ...queryParameters}` (a `Map<String, String>`).
  static RouteDetails _fromSettings(RouteSettings settings) {
    final name = settings.name;
    final args = settings.arguments;

    if (name != null && args is Map<String, String> && _templateParam.hasMatch(name)) {
      final templateKeys = _templateParam.allMatches(name).map((m) => m.group(1)!).toSet();
      final path = <String, String>{
        for (final e in args.entries)
          if (templateKeys.contains(e.key)) e.key: e.value,
      };
      final query = <String, String>{
        for (final e in args.entries)
          if (!templateKeys.contains(e.key)) e.key: e.value,
      };
      return RouteDetails(
        name: name,
        location: fillTemplate(name, path, query),
        pathParams: path,
        queryParams: query,
        source: RouteSource.goRouter,
      );
    }

    String? location;
    Map<String, String>? query;
    if (name != null && name.startsWith('/')) {
      location = name;
      final uri = Uri.tryParse(name);
      if (uri != null && uri.queryParameters.isNotEmpty) query = uri.queryParameters;
    }
    return RouteDetails(
      name: name,
      location: location,
      queryParams: query,
      arguments: args,
      source: RouteSource.navigator,
    );
  }

  /// `/users/:id` + `{id: 42}` + `{tab: a}` -> `/users/42?tab=a`.
  static String fillTemplate(String template, Map<String, String> path, Map<String, String> query) {
    var out = template.replaceAllMapped(_templateParam, (m) {
      final key = m.group(1)!;
      final prefix = m.group(0)!.startsWith('/') ? '/' : '';
      return '$prefix${Uri.encodeComponent(path[key] ?? ':$key')}';
    });
    if (query.isNotEmpty) {
      out += '?${Uri(queryParameters: query).query}';
    }
    return out;
  }
}
