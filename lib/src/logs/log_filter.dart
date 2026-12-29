import 'package:flutter/foundation.dart';

import 'log_entry.dart';

/// Immutable description of which log entries to show.
///
/// [apply] is a pure function, so it is trivial to unit test.
@immutable
class LogFilter {
  const LogFilter({
    this.minLevel = LogLevel.verbose,
    this.sources = const <LogSource>{LogSource.app, LogSource.console, LogSource.flutterError},
    this.tag,
    this.query = '',
    this.mutePatterns = const <String>[],
  });

  final LogLevel minLevel;

  /// Sources to include.
  final Set<LogSource> sources;

  /// Exact tag, or null for all.
  final String? tag;

  /// Case-insensitive substring search over message, tag and error.
  final String query;

  /// Entries matching any pattern are hidden. A pattern written as `/regex/`
  /// is a case-insensitive regular expression; anything else is a
  /// case-insensitive substring.
  final List<String> mutePatterns;

  LogFilter copyWith({
    LogLevel? minLevel,
    Set<LogSource>? sources,
    Object? tag = _unset,
    String? query,
    List<String>? mutePatterns,
  }) => LogFilter(
    minLevel: minLevel ?? this.minLevel,
    sources: sources ?? this.sources,
    tag: identical(tag, _unset) ? this.tag : tag as String?,
    query: query ?? this.query,
    mutePatterns: mutePatterns ?? this.mutePatterns,
  );

  static const Object _unset = Object();

  bool matches(LogEntry e) {
    if (e.level.index < minLevel.index) return false;
    if (!sources.contains(e.source)) return false;
    if (tag != null && e.tag != tag) return false;
    final haystack = '${e.message}\n${e.tag ?? ''}\n${e.error ?? ''}';
    if (mutePatterns.isNotEmpty) {
      // Each field on its own so regex anchors (^ $) behave as expected.
      for (final field in <String>[e.message, e.tag ?? '', '${e.error ?? ''}']) {
        if (field.isNotEmpty && isMuted(field, mutePatterns)) return false;
      }
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty && !haystack.toLowerCase().contains(q)) return false;
    return true;
  }

  /// Entries (input order preserved) that pass the filter.
  static List<LogEntry> apply(Iterable<LogEntry> entries, LogFilter filter) =>
      entries.where(filter.matches).toList();

  /// Whether [text] matches any of [patterns].
  static bool isMuted(String text, Iterable<String> patterns) {
    final lower = text.toLowerCase();
    for (final raw in patterns) {
      final p = raw.trim();
      if (p.isEmpty) continue;
      if (p.length > 2 && p.startsWith('/') && p.endsWith('/')) {
        try {
          if (RegExp(p.substring(1, p.length - 1), caseSensitive: false).hasMatch(text)) {
            return true;
          }
          continue;
        } on FormatException {
          // Invalid regex: fall back to a plain substring match.
        }
      }
      if (lower.contains(p.toLowerCase())) return true;
    }
    return false;
  }
}
