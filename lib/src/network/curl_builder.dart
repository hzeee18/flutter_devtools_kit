import 'network_entry.dart';

/// Builds a copy-pasteable cURL command from a [NetworkEntry].
///
/// Headers are whatever the entry stored, so masked headers stay masked.
class CurlBuilder {
  const CurlBuilder._();

  static String build(NetworkEntry e) {
    final parts = <String>['curl'];
    final method = e.method.toUpperCase();
    if (method == 'HEAD') {
      parts.add('-I');
    } else if (method != 'GET') {
      parts.add('-X $method');
    }
    parts.add(_quote(e.uri.toString()));
    e.requestHeaders.forEach((k, v) {
      parts.add('-H ${_quote('$k: $v')}');
    });
    final body = e.requestBody;
    if (body != null && body.isNotEmpty) {
      parts.add('--data-raw ${_quote(body)}');
    }
    return parts.join(' \\\n  ');
  }

  /// POSIX single-quote escaping.
  static String _quote(String s) => "'${s.replaceAll("'", r"'\''")}'";
}
