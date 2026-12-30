import 'package:flutter/foundation.dart';

import 'route_entry.dart';

/// Which route events to show. [apply] is a pure function.
@immutable
class RouteFilter {
  const RouteFilter({this.types = const <RouteEventType>{}, this.query = ''});

  /// Event types to include; empty means all.
  final Set<RouteEventType> types;

  /// Case-insensitive substring over route name, location, param keys and
  /// values, arguments, extra, previous route and event type.
  final String query;

  RouteFilter copyWith({Set<RouteEventType>? types, String? query}) =>
      RouteFilter(types: types ?? this.types, query: query ?? this.query);

  bool matches(RouteEntry e) {
    if (types.isNotEmpty && !types.contains(e.type)) return false;
    final q = query.trim().toLowerCase();
    return q.isEmpty || e.searchText.contains(q);
  }

  /// Entries (input order preserved) that pass the filter.
  static List<RouteEntry> apply(Iterable<RouteEntry> entries, RouteFilter filter) =>
      entries.where(filter.matches).toList();
}
