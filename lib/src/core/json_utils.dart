import 'dart:convert';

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

  /// Best-effort string form of an arbitrary body object (Dio data etc.).
  static String? stringify(Object? data) {
    if (data == null) return null;
    if (data is String) return data;
    if (data is List<int>) return null;
    try {
      return jsonEncode(data);
    } catch (_) {
      return data.toString();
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
