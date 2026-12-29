import 'package:flutter/foundation.dart';

import '../core/devtools_config.dart';
import '../core/ring_buffer.dart';
import 'log_entry.dart';
import 'log_filter.dart';

/// In-memory log collector (ring buffer) with filtering and export.
class DevtoolsLogger extends ChangeNotifier {
  DevtoolsLogger({LogsConfig config = const LogsConfig()})
    : _config = config,
      _buffer = RingBuffer<LogEntry>(config.maxEntries) {
    _mutePatterns.addAll(config.mutePatterns);
  }

  LogsConfig _config;
  final RingBuffer<LogEntry> _buffer;
  int _nextId = 1;
  int _errorCount = 0;
  final List<String> _mutePatterns = <String>[];

  LogsConfig get config => _config;

  void configure(LogsConfig config) {
    _config = config;
    _buffer.capacity = config.maxEntries;
    _mutePatterns
      ..clear()
      ..addAll(config.mutePatterns);
    _errorCount = _buffer.toList().where((e) => e.level == LogLevel.error).length;
    notifyListeners();
  }

  /// Oldest first.
  List<LogEntry> get entries => _buffer.toList();
  int get length => _buffer.length;

  /// Number of error-level entries currently in the buffer.
  int get errorCount => _errorCount;

  /// Distinct tags currently in the buffer (sorted).
  List<String> get tags {
    final set = <String>{
      for (final e in _buffer.toList())
        if (e.tag != null && e.tag!.isNotEmpty) e.tag!,
    };
    return set.toList()..sort();
  }

  LogEntry add(
    String message, {
    LogLevel level = LogLevel.info,
    String? tag,
    Object? error,
    StackTrace? stackTrace,
    LogSource source = LogSource.app,
  }) {
    final entry = LogEntry(
      id: _nextId++,
      time: DateTime.now(),
      level: level,
      message: message,
      tag: tag,
      error: error,
      stackTrace: stackTrace,
      source: source,
    );
    final evicted = _buffer.add(entry);
    if (level == LogLevel.error) _errorCount++;
    if (evicted != null && evicted.level == LogLevel.error) _errorCount--;
    notifyListeners();
    return entry;
  }

  void verbose(String m, {String? tag}) => add(m, level: LogLevel.verbose, tag: tag);
  void debug(String m, {String? tag}) => add(m, level: LogLevel.debug, tag: tag);
  void info(String m, {String? tag}) => add(m, level: LogLevel.info, tag: tag);
  void warning(String m, {String? tag}) => add(m, level: LogLevel.warning, tag: tag);
  void error(String m, {String? tag, Object? error, StackTrace? stackTrace}) =>
      add(m, level: LogLevel.error, tag: tag, error: error, stackTrace: stackTrace);

  void clear() {
    _buffer.clear();
    _errorCount = 0;
    notifyListeners();
  }

  /// Entries (oldest first) passing [filter]; mute patterns of the logger are
  /// always added on top of the filter's own.
  List<LogEntry> filter(LogFilter filter) => LogFilter.apply(
    _buffer.toList(),
    filter.copyWith(mutePatterns: <String>[...filter.mutePatterns, ..._mutePatterns]),
  );

  /// Mute patterns (from config + added in the UI).
  List<String> get mutePatterns => List<String>.unmodifiable(_mutePatterns);

  void addMutePattern(String pattern) {
    final p = pattern.trim();
    if (p.isEmpty || _mutePatterns.contains(p)) return;
    _mutePatterns.add(p);
    notifyListeners();
  }

  void removeMutePattern(String pattern) {
    if (_mutePatterns.remove(pattern)) notifyListeners();
  }

  /// Plain-text export of [entries] (defaults to the whole buffer).
  String exportText([Iterable<LogEntry>? entries]) =>
      (entries ?? _buffer.toList()).map((e) => e.toText()).join('\n');
}
