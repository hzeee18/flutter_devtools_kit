import 'dart:convert';

import '../core/json_utils.dart';

/// Accumulates body bytes up to a limit while counting the real size.
class BodyCollector {
  BodyCollector(this.maxBytes);

  final int maxBytes;
  final List<int> _bytes = <int>[];
  int total = 0;
  bool truncated = false;

  void add(List<int> chunk) {
    total += chunk.length;
    final room = maxBytes - _bytes.length;
    if (room <= 0) {
      truncated = truncated || chunk.isNotEmpty;
      return;
    }
    if (chunk.length <= room) {
      _bytes.addAll(chunk);
    } else {
      _bytes.addAll(chunk.sublist(0, room));
      truncated = true;
    }
  }

  /// Decoded text, or a placeholder for binary content, or null when empty.
  String? decode(String? contentType) {
    if (total == 0) return null;
    if (!JsonUtils.isTextual(contentType)) return '[binary $total bytes]';
    return utf8.decode(_bytes, allowMalformed: true);
  }
}
