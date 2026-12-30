import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared UI helpers.
class UiUtils {
  const UiUtils._();

  static String formatBytes(int? bytes) {
    if (bytes == null) return '-';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String formatDuration(Duration? d) {
    if (d == null) return '-';
    if (d.inMilliseconds < 1000) return '${d.inMilliseconds} ms';
    return '${(d.inMilliseconds / 1000).toStringAsFixed(2)} s';
  }

  static String formatTime(DateTime t, {bool millis = true}) {
    String two(int n) => n.toString().padLeft(2, '0');
    final base = '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    return millis ? '$base.${t.millisecond.toString().padLeft(3, '0')}' : base;
  }

  /// Copies [text] and shows [message] in the nearest ScaffoldMessenger.
  static Future<void> copy(BuildContext context, String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    toast(context, message);
  }

  /// Brief confirmation in the nearest ScaffoldMessenger. An action whose
  /// result is off screen needs to say it happened.
  static void toast(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(milliseconds: 1800),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
