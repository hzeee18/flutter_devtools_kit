import 'dart:io' show stdout;

import 'package:flutter/foundation.dart';

import 'log_entry.dart';

/// Pretty console rendering of a [LogEntry]. Pure: [format] has no side effects.
///
/// ```
/// 12:34:56.789 ERROR   [bloc] CartBloc: add failed
///                            error: StateError: nope
///                            #0 main (file.dart:10)
/// ```
class LogConsoleFormatter {
  const LogConsoleFormatter._();

  static const String _esc = '\x1B[';
  static const String _reset = '\x1B[0m';

  /// Width the level name is padded to (`VERBOSE`).
  static const int levelWidth = 7;

  static String _sgr(LogLevel level) => switch (level) {
    LogLevel.verbose => '90', // bright black
    LogLevel.debug => '36', // cyan
    LogLevel.info => '32', // green
    LogLevel.warning => '33', // yellow
    LogLevel.error => '31', // red
  };

  static String _wrap(String text, String code, bool ansi) =>
      ansi ? '$_esc${code}m$text$_reset' : text;

  /// One entry as one block of text (no trailing newline). Continuation lines
  /// of the message, the error and the stack trace are indented under the
  /// message column.
  static String format(LogEntry e, {required bool ansi}) {
    final t = e.time;
    String two(int n) => n.toString().padLeft(2, '0');
    final time =
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.'
        '${t.millisecond.toString().padLeft(3, '0')}';
    final level = e.level.name.toUpperCase().padRight(levelWidth);
    final tag = e.tag != null && e.tag!.isNotEmpty ? '[${e.tag}] ' : '';

    final code = _sgr(e.level);
    final head =
        '${_wrap(time, '90', ansi)} ${_wrap(level, '1;$code', ansi)} ${_wrap(tag, '90', ansi)}';
    // Visible width of the part before the message, for continuation lines.
    final indent = ' ' * (time.length + 1 + levelWidth + 1 + tag.length);

    final body = e.level.index >= LogLevel.warning.index;
    String colorBody(String s) => body ? _wrap(s, code, ansi) : s;

    final msgLines = e.message.split('\n');
    final out = StringBuffer(head)..write(colorBody(msgLines.first));
    for (final l in msgLines.skip(1)) {
      out
        ..write('\n')
        ..write(indent)
        ..write(colorBody(l));
    }
    if (e.error != null) {
      final errLines = '${e.error}'.split('\n');
      out
        ..write('\n')
        ..write(indent)
        ..write(_wrap('error: ${errLines.first}', code, ansi));
      for (final l in errLines.skip(1)) {
        out
          ..write('\n')
          ..write(indent)
          ..write(_wrap(l, code, ansi));
      }
    }
    if (e.stackTrace != null) {
      for (final l in e.stackTrace.toString().trimRight().split('\n')) {
        out
          ..write('\n')
          ..write(indent)
          ..write(_wrap(l, '90', ansi));
      }
    }
    return out.toString();
  }

  /// Whether the process's stdout renders ANSI escapes. `false` on the web and
  /// on devices whose stdout is not a terminal (use `LogsConfig.ansiColors`
  /// to force it when your IDE console renders colors anyway).
  static bool detectAnsi() {
    if (kIsWeb) return false;
    try {
      return stdout.hasTerminal && stdout.supportsAnsiEscapes;
    } catch (_) {
      return false;
    }
  }
}
