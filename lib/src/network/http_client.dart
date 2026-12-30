import 'dart:async';

import 'package:http/http.dart' as http;

import '../core/devtools.dart';
import '../core/json_utils.dart';
import 'body_collector.dart';
import 'network_dedupe.dart';
import 'network_entry.dart';
import 'network_store.dart';
import 'sim/sim_plan.dart';

/// `package:http` client wrapper that records requests.
///
/// ```dart
/// final client = DevtoolsHttpClient(); // wraps http.Client()
/// final res = await client.get(Uri.parse('https://example.com'));
/// ```
class DevtoolsHttpClient extends http.BaseClient {
  DevtoolsHttpClient([http.Client? inner, NetworkStore? store])
    : _inner = inner ?? http.Client(),
      _store = store;

  final http.Client _inner;
  final NetworkStore? _store;

  NetworkStore get _s => _store ?? Devtools.network;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // Kit off (release): pass through, touch nothing.
    if (!Devtools.enabled) return _inner.send(request);
    final body = _requestBody(request);
    // Network Simulation: null (and allocation-free) unless it is on.
    // This wrapper owns the entry, so the loss draw belongs here.
    final plan =
        _s.simLossDraw(request.url, request.method) ?? _s.simPlan(request.url, request.method);
    final entry = _s.begin(
      source: NetworkSource.http,
      method: request.method,
      uri: request.url,
      requestHeaders: request.headers,
      requestBody: body,
      requestBodySize: request.contentLength ?? (body == null ? 0 : JsonUtils.utf8Length(body)),
      simulation: plan?.record,
    );
    if (entry != null && plan != null) {
      await plan.wait(); // delay: before the request goes out
      if (plan.isTransportFailure) {
        // What IOClient throws: ClientException + SocketException, or a
        // TimeoutException. Recorded as simulated.
        final error = SimErrors.httpError(plan.outcome, request.url);
        _s.fail(entry, '${SimErrors.tag} $error');
        throw error;
      }
      if (plan.isResponse) return _simulated(plan, entry, request);
    }

    final http.StreamedResponse response;
    try {
      // Zone flag: the dart:io capture layer skips requests opened here.
      response = await NetworkDedupe.runSkipped(() => _inner.send(request));
    } catch (e) {
      if (entry != null) _s.fail(entry, e);
      rethrow;
    }
    if (entry == null) return response;

    _s.responseStarted(
      entry,
      statusCode: response.statusCode,
      statusMessage: response.reasonPhrase,
      headers: response.headers,
    );
    final collector = BodyCollector(_s.config.maxBodyBytes);
    final contentType = response.headers['content-type'];
    final tapped = response.stream.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (data, sink) {
          collector.add(data);
          sink.add(data);
        },
        handleError: (error, stack, sink) {
          _s.fail(entry, error);
          sink.addError(error, stack);
        },
        handleDone: (sink) {
          if (entry.isPending) {
            _s.finish(
              entry,
              bodyRaw: collector.total == 0 ? null : collector,
              contentType: contentType,
              size: collector.total,
              truncated: collector.truncated,
            );
          }
          sink.close();
        },
      ),
    );
    return http.StreamedResponse(
      tapped,
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  /// Forced status or mock: answers without touching the network.
  http.StreamedResponse _simulated(SimPlan plan, NetworkEntry entry, http.BaseRequest request) {
    final bytes = plan.bodyBytes;
    _s.complete(
      entry,
      statusCode: plan.statusCode,
      statusMessage: plan.reasonPhrase,
      headers: plan.headers,
      body: plan.body,
      contentType: plan.headers['content-type'],
      size: bytes.length,
    );
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      plan.statusCode,
      contentLength: bytes.length,
      request: request,
      headers: plan.headers,
      reasonPhrase: plan.reasonPhrase.isEmpty ? null : plan.reasonPhrase,
    );
  }

  static String? _requestBody(http.BaseRequest r) {
    if (r is http.Request) return r.body.isEmpty ? null : r.body;
    if (r is http.MultipartRequest) {
      final fields = r.fields.entries.map((e) => '${e.key}=${e.value}').join('&');
      final files = r.files.map((f) => '${f.field}=<file ${f.filename}>').join('&');
      return '[multipart] ${[fields, files].where((s) => s.isNotEmpty).join('&')}';
    }
    return null;
  }

  @override
  void close() => _inner.close();
}
