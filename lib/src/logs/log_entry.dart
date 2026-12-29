/// Severity of a log entry, lowest first.
enum LogLevel {
  verbose('V'),
  debug('D'),
  info('I'),
  warning('W'),
  error('E');

  const LogLevel(this.short);
  final String short;
}

/// Where a log entry came from.
enum LogSource {
  /// Explicit `Devtools.log(...)` / `DevtoolsLogger` calls. Always recorded.
  app,

  /// Console output: `debugPrint` / `print`. Only when console capture is on.
  console,

  /// `FlutterError.onError` and `PlatformDispatcher.onError`. Console capture only.
  flutterError,
}

class LogEntry {
  LogEntry({
    required this.id,
    required this.time,
    required this.level,
    required this.message,
    this.tag,
    this.error,
    this.stackTrace,
    this.source = LogSource.app,
  });

  final int id;
  final DateTime time;
  final LogLevel level;
  final String message;
  final String? tag;
  final Object? error;
  final StackTrace? stackTrace;
  final LogSource source;

  /// Single plain-text rendering used for copy / export.
  String toText() {
    final b = StringBuffer()
      ..write(time.toIso8601String())
      ..write(' [${level.name.toUpperCase()}]');
    if (tag != null && tag!.isNotEmpty) b.write(' [$tag]');
    b.write(' $message');
    if (error != null) b.write('\n  error: $error');
    if (stackTrace != null) b.write('\n${stackTrace.toString().trimRight()}');
    return b.toString();
  }
}
