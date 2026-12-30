import 'package:flutter/foundation.dart';

import '../core/devtools.dart';
import '../core/devtools_config.dart';
import '../core/ring_buffer.dart';
import 'header_masker.dart';
import 'network_entry.dart';
import 'sim/network_sim_store.dart';
import 'sim/sim_plan.dart';

/// Ring buffer of recorded requests. All capture paths write here.
class NetworkStore extends ChangeNotifier {
  NetworkStore({NetworkConfig config = const NetworkConfig()})
    : _config = config,
      _buffer = RingBuffer<NetworkEntry>(config.maxEntries);

  NetworkConfig _config;
  final RingBuffer<NetworkEntry> _buffer;
  int _nextId = 1;

  NetworkConfig get config => _config;

  NetworkSimStore? _sim;

  /// Network Simulation state, created on first use (a disabled kit never
  /// touches it).
  NetworkSimStore get sim => _sim ??= NetworkSimStore();

  /// The plan for a request, or `null`. Allocates nothing while simulation was
  /// never used or is off.
  SimPlan? simPlan(Uri uri, String method) {
    final s = _sim;
    if (s == null || !Devtools.enabled) return null;
    return s.plan(uri, method);
  }

  /// The packet-loss draw for one request. Call once, from the layer that owns
  /// the entry — see [NetworkSimStore.lossDraw].
  SimPlan? simLossDraw(Uri uri, String method) {
    final s = _sim;
    if (s == null || !Devtools.enabled) return null;
    return s.lossDraw(uri, method);
  }

  /// Switches simulation off (kit turned off at runtime / tests).
  void resetSimulation() => _sim?.reset();

  /// Applies new settings (buffer size is trimmed immediately).
  void configure(NetworkConfig config) {
    _config = config;
    _buffer.capacity = config.maxEntries;
    _recount();
    notifyListeners();
  }

  /// Snapshot, oldest first (a copy: use [view] when you only read).
  List<NetworkEntry> get entries => _buffer.toList();

  /// Live read-only view, oldest first. No copy.
  List<NetworkEntry> get view => _buffer.view;

  int get length => _buffer.length;

  /// Flips only when the first failed request appears / the last one goes. The
  /// floating menu listens to this instead of to the whole store.
  final ValueNotifier<bool> hasFailures = ValueNotifier<bool>(false);

  int _failed = 0;

  /// Entries that failed at transport level or returned status >= 400.
  int get failedCount => _failed;

  void _recount() {
    var n = 0;
    for (var i = 0; i < _buffer.length; i++) {
      if (_buffer[i].isError) n++;
    }
    _failed = n;
    hasFailures.value = n > 0;
  }

  void _bump(NetworkEntry e, bool wasError) {
    final now = e.isError;
    if (now == wasError) return;
    _failed += now ? 1 : -1;
    hasFailures.value = _failed > 0;
  }

  /// Whether [uri] should be recorded at all.
  bool shouldCapture(Uri uri) => !(_config.ignoreUrl?.call(uri) ?? false);

  NetworkEntry? byId(int id) {
    for (var i = _buffer.length - 1; i >= 0; i--) {
      if (_buffer[i].id == id) return _buffer[i];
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
    Object? requestBodyRaw,
    int? requestBodySize,
    bool requestBodyTruncated = false,
    DateTime? startedAt,
    NetworkSimulation? simulation,
  }) {
    if (!Devtools.enabled || !shouldCapture(uri)) return null;
    final entry = NetworkEntry(
      id: _nextId++,
      source: source,
      method: method.toUpperCase(),
      uri: uri,
      startedAt: startedAt ?? DateTime.now(),
      requestHeaders: _mask(requestHeaders),
      requestBody: requestBody,
      requestBodyRaw: requestBodyRaw,
      requestBodySize: requestBodySize ?? requestBody?.length ?? 0,
      bodyCap: _config.maxBodyBytes,
      bodyMask: _config.bodyMask,
      requestBodyTruncated: requestBodyTruncated,
      simulation: simulation,
    );
    final evicted = _buffer.add(entry);
    if (evicted != null && evicted.isError) _failed--;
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
    final was = entry.isError;
    entry
      ..statusCode = statusCode
      ..statusMessage = statusMessage
      ..responseHeaders = _mask(headers);
    _bump(entry, was);
    notifyListeners();
  }

  /// Finishes an entry with its body.
  ///
  /// [body] is already text; [bodyRaw] (a `BodyCollector` or any object) is
  /// kept as is and only turned into text when a screen shows it.
  void finish(
    NetworkEntry entry, {
    String? body,
    Object? bodyRaw,
    String? contentType,
    int? size,
    bool truncated = false,
  }) {
    if (bodyRaw != null) {
      entry.setResponseRaw(bodyRaw, contentType: contentType, size: size, truncated: truncated);
    } else {
      entry
        ..responseBody = body
        ..responseSize = size ?? body?.length
        ..responseBodyTruncated = truncated;
    }
    entry.endedAt = DateTime.now();
    notifyListeners();
  }

  /// One-shot: status + headers + body (Dio / http buffered responses).
  void complete(
    NetworkEntry entry, {
    required int statusCode,
    String? statusMessage,
    Map<String, String> headers = const <String, String>{},
    String? body,
    Object? bodyRaw,
    String? contentType,
    int? size,
    bool truncated = false,
  }) {
    responseStarted(entry, statusCode: statusCode, statusMessage: statusMessage, headers: headers);
    finish(
      entry,
      body: body,
      bodyRaw: bodyRaw,
      contentType: contentType,
      size: size,
      truncated: truncated,
    );
  }

  /// Marks a transport-level failure.
  void fail(NetworkEntry entry, Object error) {
    final was = entry.isError;
    entry
      ..error = error.toString()
      ..endedAt = DateTime.now();
    _bump(entry, was);
    notifyListeners();
  }

  void clear() {
    _buffer.clear();
    _failed = 0;
    hasFailures.value = false;
    notifyListeners();
  }
}
