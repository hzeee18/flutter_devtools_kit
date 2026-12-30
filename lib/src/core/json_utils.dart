import 'dart:convert';

import 'value_formatter.dart';

/// Small JSON / text helpers shared by the Network and Logs UIs.
class JsonUtils {
  const JsonUtils._();

  static const JsonEncoder _pretty = JsonEncoder.withIndent('  ');

  /// Pretty-prints [text] if it is valid JSON object/array, else returns null.
  static String? tryPretty(String? text) {
    if (text == null) return null;
    final t = text.trim();
    if (t.isEmpty || !(t.startsWith('{') || t.startsWith('['))) return null;
    try {
      return _pretty.convert(jsonDecode(t));
    } catch (_) {
      return null;
    }
  }

  /// Pretty-prints any Dart value (maps, lists, objects with `toJson` /
  /// `toMap`, enums, models with a useful `toString`...). See
  /// [DevtoolsValueFormatter]. `null` stays `null`; never throws.
  static String? prettyValue(Object? value) {
    if (value == null) return null;
    return DevtoolsValueFormatter.format(value).text;
  }

  /// UTF-8 size of [text] without allocating the encoded bytes.
  static int utf8Length(String text) {
    var n = 0;
    final units = text.codeUnits;
    for (var i = 0; i < units.length; i++) {
      final c = units[i];
      if (c < 0x80) {
        n += 1;
      } else if (c < 0x800) {
        n += 2;
      } else if (c >= 0xD800 && c <= 0xDBFF && i + 1 < units.length) {
        n += 4; // surrogate pair
        i++;
      } else {
        n += 3;
      }
    }
    return n;
  }

  /// Best-effort string form of an arbitrary body object (Dio data etc.).
  static String? stringify(Object? data) {
    if (data == null) return null;
    if (data is String) return data;
    if (data is List<int>) return null;
    try {
      return jsonEncode(data);
    } catch (_) {
      // Models with toJson / toMap / a useful toString, cycles, huge values.
      return DevtoolsValueFormatter.inline(data, maxLength: 256 * 1024);
    }
  }

  /// Whether a content type carries text we can show.
  static bool isTextual(String? contentType) {
    if (contentType == null || contentType.isEmpty) return true;
    final ct = contentType.toLowerCase();
    return ct.contains('json') ||
        ct.startsWith('text/') ||
        ct.contains('xml') ||
        ct.contains('x-www-form-urlencoded') ||
        ct.contains('javascript') ||
        ct.contains('graphql') ||
        ct.contains('html');
  }
}
