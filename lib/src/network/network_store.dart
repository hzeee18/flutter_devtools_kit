import 'package:flutter/foundation.dart';

import '../core/devtools_config.dart';
import '../core/ring_buffer.dart';
import 'header_masker.dart';
import 'network_entry.dart';

/// Ring buffer of recorded requests. All capture paths write here.
class NetworkStore extends ChangeNotifier {
  NetworkStore({NetworkConfig config = const NetworkConfig()})
    : _config = config,
      _buffer = RingBuffer<NetworkEntry>(config.maxEntries);

  NetworkConfig _config;
  final RingBuffer<NetworkEntry> _buffer;
  int _nextId = 1;

  NetworkConfig get config => _config;

  /// Applies new settings (buffer size is trimmed immediately).
  void configure(NetworkConfig config) {
    _config = config;
    _buffer.capacity = config.maxEntries;
    notifyListeners();
  }

  /// Oldest first.
  List<NetworkEntry> get entries => _buffer.toList();

  int get length => _buffer.length;

  /// Entries that failed at transport level or returned status >= 400.
  int get failedCount => _buffer.toList().where((e) => e.isError).length;

  /// Whether [uri] should be recorded at all.
  bool shouldCapture(Uri uri) => !(_config.ignoreUrl?.call(uri) ?? false);

  NetworkEntry? byId(int id) {
    for (final e in _buffer.toList().reversed) {
      if (e.id == id) return e;
    }
    return null;
  }

  Map<String, String> _mask(Map<String, String> h) => HeaderMasker.mask(
    h,
    enabled: _config.maskSensitiveHeaders,
    sensitive: _config.sensitiveHeaders,
    maskValue: _config.maskValue,
  );

  /// Records the start of a request. Returns null when the URL is ignored.
  NetworkEntry? begin({
    required NetworkSource source,
    required String method,
    required Uri uri,
    Map<String, String> requestHeaders = const <String, String>{},
    String? requestBody,
    int? requestBodySize,
    bool requestBodyTruncated = false,
    DateTime? startedAt,
  }) {
    if (!shouldCapture(uri)) return null;
    final entry = NetworkEntry(
      id: _nextId++,
      source: source,
      method: method.toUpperCase(),
      uri: uri,
      startedAt: startedAt ?? DateTime.now(),
      requestHeaders: _mask(requestHeaders),
      requestBody: requestBody,
      requestBodySize: requestBodySize ?? requestBody?.length ?? 0,
      requestBodyTruncated: requestBodyTruncated,
    );
    _buffer.add(entry);
    notifyListeners();
    return entry;
  }

  /// Sets status + headers when the response starts (body may still stream).
  void responseStarted(
    NetworkEntry entry, {
    required int statusCode,
    String? statusMessage,
    Map<String, String> headers = const <String, String>{},
  }) {
    entry
      ..statusCode = statusCode
      ..statusMessage = statusMessage
      ..responseHeaders = _mask(headers);
    notifyListeners();
  }

  /// Finishes an entry with its body.
  void finish(NetworkEntry entry, {String? body, int? size, bool truncated = false}) {
    entry
      ..responseBody = body
      ..responseSize = size ?? body?.length
      ..responseBodyTruncated = truncated
      ..endedAt = DateTime.now();
    notifyListeners();
  }

  /// One-shot: status + headers + body (Dio / http buffered responses).
  void complete(
    NetworkEntry entry, {
    required int statusCode,
    String? statusMessage,
    Map<String, String> headers = const <String, String>{},
    String? body,
    int? size,
    bool truncated = false,
  }) {
    responseStarted(entry, statusCode: statusCode, statusMessage: statusMessage, headers: headers);
    finish(entry, body: body, size: size, truncated: truncated);
  }

  /// Marks a transport-level failure.
  void fail(NetworkEntry entry, Object error) {
    entry
      ..error = error.toString()
      ..endedAt = DateTime.now();
    notifyListeners();
  }

  void clear() {
    _buffer.clear();
    notifyListeners();
  }
}
