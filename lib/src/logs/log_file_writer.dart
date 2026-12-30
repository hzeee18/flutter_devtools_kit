import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/widgets.dart';

import 'log_entry.dart';

/// Resolves the directory log files live in.
typedef LogDirectoryResolver = Future<Directory> Function();

/// Appends log entries to rotating text files.
///
/// - **One handle:** the active file stays open between batches.
/// - **Non-blocking:** [write] only queues a line; a timer (and error-level
///   entries, and app pause) trigger an async [flush] that appends a batch.
/// - **Rotating:** the active file is `devtools.log`; when a batch would push it
///   past [maxFileSizeBytes] it becomes `devtools.1.log`, the previous
///   `devtools.1.log` becomes `devtools.2.log`, and so on. At most [maxFiles]
///   files exist (active + rotated); the oldest is deleted.
/// - **Never throws:** any I/O error disables the writer, drops what is
///   queued and calls [onFailure] once.
class LogFileWriter {
  LogFileWriter({
    required this.resolveDirectory,
    this.maxFileSizeBytes = 2 * 1024 * 1024,
    this.maxFiles = 3,
    this.minLevel = LogLevel.verbose,
    this.flushInterval = const Duration(seconds: 2),
    this.onFailure,
  }) : assert(maxFileSizeBytes > 0),
       assert(maxFiles > 0);

  static const String baseName = 'devtools';
  static const String extension = 'log';

  final LogDirectoryResolver resolveDirectory;
  final int maxFileSizeBytes;
  final int maxFiles;
  final LogLevel minLevel;
  final Duration flushInterval;

  /// Called once, with a short reason, when writing failed and the writer
  /// turned itself off.
  final void Function(String reason)? onFailure;

  /// Upper bound of queued, not yet written lines (oldest dropped).
  static const int _maxPending = 5000;

  final List<String> _pending = <String>[];
  Timer? _timer;
  Future<void> _tail = Future<void>.value();
  Directory? _dir;
  RandomAccessFile? _sink; // one handle, reused across batches
  int? _size;
  bool _disabled = false;

  /// True after a write failure; nothing is recorded any more.
  bool get isDisabled => _disabled;

  /// Queues [entry] (ignored below [minLevel] or when disabled).
  void write(LogEntry entry) {
    if (_disabled || entry.level.index < minLevel.index) return;
    _pending.add(entry.toText());
    if (_pending.length > _maxPending) _pending.removeAt(0);
    if (entry.level == LogLevel.error) {
      unawaited(flush()); // might be the last thing before a crash
    } else {
      _timer ??= Timer(flushInterval, () {
        _timer = null;
        unawaited(flush());
      });
    }
  }

  /// Writes everything queued so far. Safe to call at any time; calls are
  /// serialised so batches never interleave.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    final run = _tail.then((_) => _flushNow());
    _tail = run.catchError((_) {});
    return run;
  }

  Future<void> _flushNow() async {
    if (_disabled || _pending.isEmpty) return;
    final lines = List<String>.of(_pending);
    _pending.clear();
    try {
      final dir = await directory();
      final active = _file(dir, 0);
      _size ??= await active.exists() ? await active.length() : 0;

      final buf = BytesBuilder(copy: false);
      for (final line in lines) {
        final bytes = utf8.encode('$line\n');
        final used = _size! + buf.length;
        if (used > 0 && used + bytes.length > maxFileSizeBytes) {
          await _append(active, buf);
          await _rotate(dir);
        }
        buf.add(bytes);
      }
      await _append(active, buf);
    } catch (e) {
      _fail('$e');
    }
  }

  Future<void> _append(File file, BytesBuilder buf) async {
    if (buf.isEmpty) return;
    final bytes = buf.takeBytes();
    final sink = _sink ??= await file.open(mode: FileMode.append);
    await sink.writeFrom(bytes);
    await sink.flush();
    _size = _size! + bytes.length;
  }

  Future<void> _closeSink() async {
    final sink = _sink;
    _sink = null;
    try {
      await sink?.close();
    } catch (_) {}
  }

  Future<void> _rotate(Directory dir) async {
    await _closeSink();
    final active = _file(dir, 0);
    if (maxFiles <= 1) {
      if (await active.exists()) await active.delete();
    } else {
      final oldest = _file(dir, maxFiles - 1);
      if (await oldest.exists()) await oldest.delete();
      for (var i = maxFiles - 1; i >= 1; i--) {
        final src = _file(dir, i - 1);
        if (await src.exists()) await src.rename(_file(dir, i).path);
      }
    }
    _size = 0;
  }

  void _fail(String reason) {
    if (_disabled) return;
    _disabled = true;
    _pending.clear();
    _timer?.cancel();
    _timer = null;
    unawaited(_closeSink());
    try {
      onFailure?.call(reason);
    } catch (_) {}
  }

  File _file(Directory dir, int index) {
    final name = index == 0 ? '$baseName.$extension' : '$baseName.$index.$extension';
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  /// The (created) log directory. Throws when it cannot be resolved; callers
  /// that must not throw catch it.
  Future<Directory> directory() async {
    final cached = _dir;
    if (cached != null) return cached;
    final dir = await resolveDirectory();
    if (!await dir.exists()) await dir.create(recursive: true);
    return _dir = dir;
  }

  /// Existing log files, active first then newest to oldest rotated.
  Future<List<File>> files() async {
    try {
      final dir = await directory();
      final out = <File>[];
      for (var i = 0; i < maxFiles; i++) {
        final f = _file(dir, i);
        if (await f.exists()) out.add(f);
      }
      return out;
    } catch (_) {
      return const <File>[];
    }
  }

  /// Deletes every log file (the queue is flushed first).
  Future<void> deleteFiles() async {
    await flush();
    await _closeSink();
    try {
      for (final f in await files()) {
        await f.delete();
      }
      _size = 0;
    } catch (e) {
      _fail('$e');
    }
  }

  /// Flushes and stops the timer. The writer can still be used afterwards.
  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    await flush();
    await _closeSink();
  }
}

/// Flushes a [LogFileWriter] when the app is backgrounded or going away, so
/// the log survives the OS killing the process.
class LogFlushObserver with WidgetsBindingObserver {
  LogFlushObserver(this._flush);

  final Future<void> Function() _flush;
  bool _attached = false;

  void attach() {
    if (_attached) return;
    try {
      WidgetsBinding.instance.addObserver(this);
      _attached = true;
    } catch (_) {
      // No binding (plain Dart tests): nothing to observe.
    }
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    unawaited(_flush());
  }
}
