/// Which capture path recorded a request.
enum NetworkSource { dio, http, io }

/// A single recorded HTTP exchange. Mutable while the request is in flight.
class NetworkEntry {
  NetworkEntry({
    required this.id,
    required this.source,
    required this.method,
    required this.uri,
    required this.startedAt,
    this.requestHeaders = const <String, String>{},
    this.requestBody,
    this.requestBodySize = 0,
    this.requestBodyTruncated = false,
  });

  final int id;
  final NetworkSource source;
  final String method;
  final Uri uri;
  final DateTime startedAt;

  Map<String, String> requestHeaders;
  String? requestBody;
  int requestBodySize;
  bool requestBodyTruncated;

  int? statusCode;
  String? statusMessage;
  Map<String, String> responseHeaders = const <String, String>{};
  String? responseBody;
  int? responseSize;
  bool responseBodyTruncated = false;
  DateTime? endedAt;

  /// Transport-level error (timeout, connection refused...), if any.
  String? error;

  bool get isPending => endedAt == null;
  bool get hasFailed => error != null;

  /// True for transport errors and HTTP status >= 400.
  bool get isError => hasFailed || (statusCode != null && statusCode! >= 400);

  Duration? get duration => endedAt?.difference(startedAt);

  String get host => uri.host;
  String get path => uri.path.isEmpty ? '/' : uri.path;

  String? get requestContentType => _header(requestHeaders, 'content-type');
  String? get responseContentType => _header(responseHeaders, 'content-type');

  static String? _header(Map<String, String> headers, String name) {
    for (final e in headers.entries) {
      if (e.key.toLowerCase() == name) return e.value;
    }
    return null;
  }
}
