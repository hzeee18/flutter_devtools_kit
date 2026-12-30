import 'dart:convert';

import '../core/json_utils.dart';
import '../core/value_formatter.dart';
import 'body_collector.dart';
import 'body_mask.dart';
import 'sim/sim_plan.dart' show NetworkSimulation;

/// Which capture path recorded a request.
enum NetworkSource { dio, http, io }

/// A single recorded HTTP exchange. Mutable while the request is in flight.
///
/// Bodies are stored raw (a string, the collected bytes, or the object Dio
/// decoded) and only turned into text, sized, capped and pretty-printed when a
/// screen asks for them; each result is memoized on the entry, so it is freed
/// with it.
class NetworkEntry {
  NetworkEntry({
    required this.id,
    required this.source,
    required this.method,
    required this.uri,
    required this.startedAt,
    this.requestHeaders = const <String, String>{},
    String? requestBody,
    Object? requestBodyRaw,
    int requestBodySize = 0,
    bool requestBodyTruncated = false,
    this.bodyCap = 256 * 1024,
    this.simulation,
    this.bodyMask = const BodyMask(),
  }) : _requestBody = bodyMask.apply(requestBody),
       _requestRaw = requestBodyRaw,
       _requestBodySize = requestBodySize,
       _requestBodyTruncated = requestBodyTruncated;

  /// Hides credentials in bodies as they become text. Applied here so the
  /// detail page, copy, cURL and the crash report all read the masked value
  /// and no caller downstream can forget.
  final BodyMask bodyMask;

  final int id;
  final NetworkSource source;
  final String method;
  final Uri uri;
  final DateTime startedAt;

  /// Longest body text kept; longer ones are cut and flagged as truncated.
  final int bodyCap;

  /// Set when Network Simulation altered this request (delay, forced error,
  /// offline or mock). `null` for a real exchange.
  final NetworkSimulation? simulation;

  bool get isSimulated => simulation != null;

  Map<String, String> requestHeaders;

  // --- Request body (lazy) ---------------------------------------------------
  String? _requestBody;
  Object? _requestRaw;
  int _requestBodySize;
  bool _requestBodyTruncated;
  String? _requestContentTypeHint;

  String? get requestBody {
    _resolveRequest();
    return _requestBody;
  }

  set requestBody(String? v) {
    _requestRaw = null;
    _requestBody = bodyMask.apply(v);
  }

  int get requestBodySize {
    _resolveRequest();
    return _requestBodySize;
  }

  set requestBodySize(int v) => _requestBodySize = v;

  bool get requestBodyTruncated {
    _resolveRequest();
    return _requestBodyTruncated;
  }

  set requestBodyTruncated(bool v) => _requestBodyTruncated = v;

  /// Whether the request body still has to be turned into text (not yet asked for).
  bool get hasPendingRequestBody => _requestRaw != null;

  void _resolveRequest() {
    final raw = _requestRaw;
    if (raw == null) return;
    _requestRaw = null;
    final r = _materialize(raw, _requestContentTypeHint ?? requestContentType, bodyCap);
    _requestBody = bodyMask.apply(r.text);
    _requestBodySize = r.size;
    _requestBodyTruncated = r.truncated;
  }

  // --- Response body (lazy) --------------------------------------------------
  String? _responseBody;
  Object? _responseRaw;
  String? _responseRawContentType;
  int? _responseSize;
  bool _responseBodyTruncated = false;

  String? get responseBody {
    _resolveResponse();
    return _responseBody;
  }

  set responseBody(String? v) {
    _responseRaw = null;
    _responseBody = bodyMask.apply(v);
  }

  int? get responseSize {
    if (_responseSize == null) _resolveResponse();
    return _responseSize;
  }

  set responseSize(int? v) => _responseSize = v;

  bool get responseBodyTruncated {
    _resolveResponse();
    return _responseBodyTruncated;
  }

  set responseBodyTruncated(bool v) => _responseBodyTruncated = v;

  bool get hasPendingResponseBody => _responseRaw != null;

  /// Stores the response body without touching it. [raw] is a `String`, a
  /// `BodyCollector` or any object (e.g. what Dio decoded). [size] is the real
  /// size when known (content-length, bytes seen).
  void setResponseRaw(Object? raw, {String? contentType, int? size, bool truncated = false}) {
    _responseRaw = raw;
    _responseRawContentType = contentType;
    _responseSize = size;
    _responseBodyTruncated = truncated;
    _responseBody = null;
  }

  void _resolveResponse() {
    final raw = _responseRaw;
    if (raw == null) return;
    _responseRaw = null;
    final r = _materialize(raw, _responseRawContentType ?? responseContentType, bodyCap);
    _responseBody = bodyMask.apply(r.text);
    _responseSize ??= r.size;
    _responseBodyTruncated = _responseBodyTruncated || r.truncated;
  }

  static ({String? text, int size, bool truncated}) _materialize(
    Object raw,
    String? contentType,
    int cap,
  ) {
    String? text;
    var size = 0;
    var truncated = false;
    if (raw is BodyCollector) {
      text = raw.decode(contentType);
      size = raw.total;
      truncated = raw.truncated;
    } else {
      text = raw is String ? raw : JsonUtils.stringify(raw);
      size = text == null ? 0 : JsonUtils.utf8Length(text);
    }
    if (text != null && text.length > cap) {
      text = text.substring(0, cap);
      truncated = true;
    }
    return (text: text, size: size, truncated: truncated);
  }

  // --- Memoized derived views (built on first display) ----------------------
  final _Memo<String?> _prettyReq = _Memo<String?>();
  final _Memo<String?> _prettyRes = _Memo<String?>();
  final _Memo<FormattedValue?> _typedReq = _Memo<FormattedValue?>();
  final _Memo<FormattedValue?> _typedRes = _Memo<FormattedValue?>();

  /// Request body pretty-printed (JSON), or `null` when it is not JSON.
  String? get requestBodyPretty => _prettyReq.of(requestBody, JsonUtils.tryPretty);
  String? get responseBodyPretty => _prettyRes.of(responseBody, JsonUtils.tryPretty);

  /// JSON bodies as typed lines for the detail view (`null` = not JSON / too big).
  FormattedValue? get requestBodyTyped => _typedReq.of(requestBody, _typedJson);
  FormattedValue? get responseBodyTyped => _typedRes.of(responseBody, _typedJson);

  static FormattedValue? _typedJson(String? body) {
    if (body == null || body.length > 60000) return null;
    final t = body.trimLeft();
    if (!(t.startsWith('{') || t.startsWith('['))) return null;
    try {
      return DevtoolsValueFormatter.format(jsonDecode(body));
    } catch (_) {
      return null;
    }
  }

  int? statusCode;
  String? statusMessage;
  Map<String, String> responseHeaders = const <String, String>{};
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

/// One cached derived value, valid while the source string is the same object.
class _Memo<T> {
  String? _src;
  T? _value;
  bool _has = false;

  T of(String? src, T Function(String? src) compute) {
    if (_has && identical(src, _src)) return _value as T;
    _src = src;
    _has = true;
    return _value = compute(src);
  }
}
