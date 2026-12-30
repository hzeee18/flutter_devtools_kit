import 'dart:convert';

/// Parsing and validation of the text fields on the Simulation page. Pure, so
/// it is tested without a widget.
class SimInput {
  const SimInput._();

  /// `null` when [text] is empty or valid JSON, otherwise a one-line message.
  static String? jsonError(String text) {
    if (text.trim().isEmpty) return null;
    try {
      jsonDecode(text);
      return null;
    } on FormatException catch (e) {
      return e.message.split('\n').first;
    } catch (e) {
      return '$e';
    }
  }

  /// Parses `Name: value` lines (blank lines are skipped). [badLine] is the
  /// first line without a name and a colon.
  static ({Map<String, String> headers, String? badLine}) parseHeaders(String text) {
    final out = <String, String>{};
    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final i = line.indexOf(':');
      if (i <= 0) return (headers: out, badLine: line);
      out[line.substring(0, i).trim()] = line.substring(i + 1).trim();
    }
    return (headers: out, badLine: null);
  }

  /// Headers back to the editable `Name: value` text.
  static String headersToText(Map<String, String> headers) =>
      headers.entries.map((e) => '${e.key}: ${e.value}').join('\n');

  /// A status code in 100..599, or `null`.
  static int? parseStatus(String text) {
    final n = int.tryParse(text.trim());
    return n != null && n >= 100 && n <= 599 ? n : null;
  }
}
