import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/devtools.dart';
import 'body_collector.dart';
import 'network_dedupe.dart';
import 'network_entry.dart';
import 'network_store.dart';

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
    final body = _requestBody(request);
    final entry = _s.begin(
      source: NetworkSource.http,
      method: request.method,
      uri: request.url,
      requestHeaders: request.headers,
      requestBody: body,
      requestBodySize: request.contentLength ?? (body == null ? 0 : utf8.encode(body).length),
    );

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
              body: collector.decode(contentType),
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
