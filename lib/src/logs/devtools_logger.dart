import 'dart:async';
import 'dart:io' show Directory, File, FileSystemEntity, Platform;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../core/devtools.dart';
import '../core/devtools_config.dart';
import '../core/ring_buffer.dart';
import '../network/network_entry.dart';
import 'log_console_formatter.dart';
import 'log_entry.dart';
import 'log_file_writer.dart';
import 'log_filter.dart';
import 'log_report.dart';

/// In-memory log collector (ring buffer) with filtering and export.
class DevtoolsLogger extends ChangeNotifier {
  DevtoolsLogger({LogsConfig config = const LogsConfig()})
    : _config = config,
      _buffer = RingBuffer<LogEntry>(config.maxEntries) {
    _mutePatterns.addAll(config.mutePatterns);
  }

  /// Returned by [add] while the kit is disabled.
  static final LogEntry _none = LogEntry(
    id: 0,
    time: DateTime.fromMillisecondsSinceEpoch(0),
    level: LogLevel.verbose,
    message: '',
  );

  LogsConfig _config;
  final RingBuffer<LogEntry> _buffer;
  int _nextId = 1;
  int _errorCount = 0;
  final List<String> _mutePatterns = <String>[];
  LogFileWriter? _writer;
  LogFlushObserver? _flushObserver;
  bool? _ansiDetected;

  /// Where pretty console text goes. Defaults to the root zone's `print` so it
  /// is neither re-captured by console capture nor routed through `debugPrint`.
  @visibleForTesting
  void Function(String text) consoleSink = _printToConsole;

  /// Supplies the latest requests for [buildReport]. Set by `Devtools`.
  Iterable<NetworkEntry> Function()? networkProvider;

  LogsConfig get config => _config;

  /// Whether file logging is currently active (enabled and not failed).
  bool get fileLogActive => _writer != null && !_writer!.isDisabled;

  /// Whether file logging was enabled but stopped after an I/O error.
  bool get fileLogFailed => _writer?.isDisabled ?? false;

  void configure(LogsConfig config) {
    final previous = _config;
    _config = config;
    _configureFileLog(previous, config);
    _buffer.capacity = config.maxEntries;
    _mutePatterns
      ..clear()
      ..addAll(config.mutePatterns);
    _errorCount = _buffer.view.where((e) => e.level == LogLevel.error).length;
    hasErrors.value = _errorCount > 0;
    notifyListeners();
  }

  /// Snapshot, oldest first (a copy: use [view] when you only read).
  List<LogEntry> get entries => _buffer.toList();

  /// Live read-only view, oldest first. No copy.
  List<LogEntry> get view => _buffer.view;
  int get length => _buffer.length;

  /// Flips only when the first error entry appears / the last one is gone. The
  /// floating menu listens to this instead of to the whole logger.
  final ValueNotifier<bool> hasErrors = ValueNotifier<bool>(false);

  /// Number of error-level entries currently in the buffer.
  int get errorCount => _errorCount;

  /// Distinct tags currently in the buffer (sorted).
  List<String> get tags {
    final set = <String>{};
    final v = _buffer.view;
    for (var i = 0; i < v.length; i++) {
      final tag = v[i].tag;
      if (tag != null && tag.isNotEmpty) set.add(tag);
    }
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
    // Disabled (release): record nothing, allocate nothing.
    if (!Devtools.enabled) return _none;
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
    hasErrors.value = _errorCount > 0;
    _writer?.write(entry);
    if (_config.prettyConsole && source == LogSource.app) _printPretty(entry);
    notifyListeners();
    return entry;
  }

  // --- Pretty console -----------------------------------------------------

  void _printPretty(LogEntry entry) {
    try {
      final ansi = _config.ansiColors ?? (_ansiDetected ??= LogConsoleFormatter.detectAnsi());
      consoleSink(LogConsoleFormatter.format(entry, ansi: ansi));
    } catch (_) {
      // Printing must never break the app.
    }
  }

  static void _printToConsole(String text) {
    // Android logcat cuts long lines; keep each print short.
    const max = 900;
    for (final line in text.split('\n')) {
      if (line.length <= max) {
        Zone.root.print(line);
        continue;
      }
      for (var i = 0; i < line.length; i += max) {
        Zone.root.print(line.substring(i, i + max > line.length ? line.length : i + max));
      }
    }
  }

  // --- File persistence ---------------------------------------------------

  void _configureFileLog(LogsConfig previous, LogsConfig next) {
    final unchanged = _writer != null && previous.sameFileSettings(next);
    if (unchanged) return;
    final old = _writer;
    _flushObserver?.detach();
    _flushObserver = null;
    _writer = null;
    if (old != null) unawaited(old.dispose());
    if (!next.enableFileLog) return;

    final writer = LogFileWriter(
      resolveDirectory: resolveLogDirectory,
      maxFileSizeBytes: next.maxFileSizeBytes,
      maxFiles: next.maxFiles,
      minLevel: next.fileLogLevel,
      onFailure: (reason) =>
          add('File logging stopped: $reason', level: LogLevel.warning, tag: 'devtools'),
    );
    _writer = writer;
    _flushObserver = LogFlushObserver(writer.flush)..attach();
  }

  /// The directory used for log files and saved reports (created if needed).
  /// Throws when it cannot be resolved.
  Future<Directory> resolveLogDirectory() async {
    final dir =
        _config.logDirectory ??
        Directory(
          '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}devtools_logs',
        );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Writes everything queued for the log files. Never throws.
  Future<void> flushFiles() async {
    try {
      await _writer?.flush();
    } catch (_) {}
  }

  /// Log files and saved reports, newest first. Never throws.
  Future<List<File>> listLogFiles() async {
    await flushFiles();
    try {
      final dir = await resolveLogDirectory();
      final files = <File>[];
      await for (final e in dir.list()) {
        if (e is! File) continue;
        final name = e.uri.pathSegments.last;
        final isLog = name.startsWith('${LogFileWriter.baseName}.') && name.endsWith('.log');
        final isReport = name.startsWith('report_') && name.endsWith('.txt');
        final isSelection = name.startsWith(selectionFilePrefix) && name.endsWith('.json');
        if (isLog || isReport || isSelection) files.add(e);
      }
      final modified = <String, DateTime>{for (final f in files) f.path: await _modified(f)};
      files.sort((a, b) => modified[b.path]!.compareTo(modified[a.path]!));
      return files;
    } catch (_) {
      return const <File>[];
    }
  }

  static Future<DateTime> _modified(FileSystemEntity f) async {
    try {
      return await f.stat().then((s) => s.modified);
    } catch (_) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
  }

  /// Deletes the log files (not saved reports). Never throws.
  Future<void> deleteLogFiles() async {
    try {
      await _writer?.deleteFiles();
      for (final f in await listLogFiles()) {
        if (f.uri.pathSegments.last.startsWith('${LogFileWriter.baseName}.')) await f.delete();
      }
    } catch (_) {}
  }

  // --- Report -------------------------------------------------------------

  /// What is known about the device and the build, newest facts last.
  ///
  /// The toolkit detects what it can without a dependency (build mode,
  /// platform, OS and Dart version, locale); everything only the app knows —
  /// its version, flavor, environment, the signed-in tester — arrives through
  /// `LogsConfig.extraReportInfo` and overrides a detected value of the same
  /// name. The Logs page shows this and [buildReport] embeds it, so what is on
  /// screen and what is pasted into a ticket cannot drift apart.
  Map<String, String> get buildInfo => <String, String>{
    ...LogReport.deviceInfo(),
    ..._config.extraReportInfo,
  };

  /// A shareable plain-text report: device / app info, the latest [maxLogs]
  /// log entries and the latest [maxNetwork] requests.
  String buildReport({int maxLogs = 200, int maxNetwork = 20}) => LogReport.build(
    now: DateTime.now(),
    info: buildInfo,
    logs: _buffer.toList(),
    network: networkProvider?.call() ?? const <NetworkEntry>[],
    maxLogs: maxLogs,
    maxNetwork: maxNetwork,
  );

  /// Writes [buildReport] to `report_<timestamp>.txt` next to the log files and
  /// returns it, or `null` when that failed. Never throws.
  Future<File?> saveReport({int maxLogs = 200, int maxNetwork = 20}) async {
    try {
      final dir = await resolveLogDirectory();
      final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[^0-9T]'), '');
      final file = File('${dir.path}${Platform.pathSeparator}report_$stamp.txt');
      await file.writeAsString(buildReport(maxLogs: maxLogs, maxNetwork: maxNetwork), flush: true);
      return file;
    } catch (e) {
      add('Could not save report: $e', level: LogLevel.warning, tag: 'devtools');
      return null;
    }
  }

  /// File name prefix of saved Xray selections (`xray_selection_<stamp>.json`).
  static const String selectionFilePrefix = 'xray_selection_';

  /// Writes [content] to `<prefix><timestamp>.<extension>` next to the log
  /// files and returns it, or `null` when that failed. Never throws.
  Future<File?> saveTextFile({
    required String prefix,
    required String extension,
    required String content,
  }) async {
    try {
      final dir = await resolveLogDirectory();
      final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[^0-9T]'), '');
      final file = File('${dir.path}${Platform.pathSeparator}$prefix$stamp.$extension');
      await file.writeAsString(content, flush: true);
      return file;
    } catch (e) {
      add('Could not save $prefix file: $e', level: LogLevel.warning, tag: 'devtools');
      return null;
    }
  }

  /// Saves an Xray selection export as `xray_selection_<timestamp>.json`.
  Future<File?> saveXraySelection(String json) =>
      saveTextFile(prefix: selectionFilePrefix, extension: 'json', content: json);

  void verbose(String m, {String? tag}) => add(m, level: LogLevel.verbose, tag: tag);
  void debug(String m, {String? tag}) => add(m, level: LogLevel.debug, tag: tag);
  void info(String m, {String? tag}) => add(m, level: LogLevel.info, tag: tag);
  void warning(String m, {String? tag}) => add(m, level: LogLevel.warning, tag: tag);
  void error(String m, {String? tag, Object? error, StackTrace? stackTrace}) =>
      add(m, level: LogLevel.error, tag: tag, error: error, stackTrace: stackTrace);

  void clear() {
    _buffer.clear();
    _errorCount = 0;
    hasErrors.value = false;
    notifyListeners();
  }

  /// Entries (oldest first) passing [filter]; mute patterns of the logger are
  /// always added on top of the filter's own.
  List<LogEntry> filter(LogFilter filter) => LogFilter.apply(
    _buffer.view,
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
