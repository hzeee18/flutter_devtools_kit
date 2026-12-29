import 'dart:convert';

import 'package:dio/dio.dart';

import '../core/devtools.dart';
import '../core/json_utils.dart';
import 'network_dedupe.dart';
import 'network_entry.dart';
import 'network_store.dart';

/// Dio interceptor that records requests into the devtools network store.
///
/// ```dart
/// final dio = Dio()..interceptors.add(DevtoolsDioInterceptor());
/// ```
///
/// Add it as the **last** interceptor so it sees final headers and bodies.
class DevtoolsDioInterceptor extends Interceptor {
  DevtoolsDioInterceptor({NetworkStore? store}) : _store = store;

  final NetworkStore? _store;
  static const String _extraKey = '_devtools_kit_entry';

  NetworkStore get _s => _store ?? Devtools.network;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final headers = _flatten(options.headers);
    final ct = options.contentType;
    if (ct != null && !headers.keys.any((k) => k.toLowerCase() == 'content-type')) {
      headers['content-type'] = ct;
    }
    final body = _bodyOf(options.data);
    final entry = _s.begin(
      source: NetworkSource.dio,
      method: options.method,
      uri: options.uri,
      requestHeaders: headers,
      requestBody: body,
      requestBodySize: body == null ? 0 : utf8.encode(body).length,
    );
    if (entry != null) {
      options.extra[_extraKey] = entry;
      // Tell the dart:io capture layer to skip this request. It strips the
      // header before anything is written, so the server never receives it.
      if (NetworkDedupe.overridesActive) {
        options.headers[NetworkDedupe.markerHeader] = '1';
      }
    }
    handler.next(options);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _complete(response);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final entry = err.requestOptions.extra[_extraKey];
    if (entry is NetworkEntry) {
      final res = err.response;
      if (res != null) {
        _complete(res);
        if (entry.error == null && res.statusCode == null) {
          _s.fail(entry, err.message ?? err.type.name);
        }
      } else {
        _s.fail(entry, '${err.type.name}: ${err.message ?? err.error ?? ''}');
      }
    }
    handler.next(err);
  }

  void _complete(Response<dynamic> response) {
    final entry = response.requestOptions.extra[_extraKey];
    if (entry is! NetworkEntry) return;
    final body = _bodyOf(response.data);
    final max = _s.config.maxBodyBytes;
    final bytes = body == null ? 0 : utf8.encode(body).length;
    _s.complete(
      entry,
      statusCode: response.statusCode ?? 0,
      statusMessage: response.statusMessage,
      headers: <String, String>{
        for (final e in response.headers.map.entries) e.key: e.value.join(', '),
      },
      body: body != null && body.length > max ? body.substring(0, max) : body,
      size: bytes,
      truncated: body != null && body.length > max,
    );
  }

  static Map<String, String> _flatten(Map<String, dynamic> headers) => <String, String>{
    for (final e in headers.entries) e.key: '${e.value}',
  };

  static String? _bodyOf(Object? data) {
    if (data == null) return null;
    if (data is FormData) {
      final fields = data.fields.map((e) => '${e.key}=${e.value}').join('&');
      final files = data.files.map((e) => '${e.key}=<file ${e.value.filename}>').join('&');
      return '[FormData] ${[fields, files].where((s) => s.isNotEmpty).join('&')}';
    }
    if (data is List<int>) return '[binary ${data.length} bytes]';
    if (data is Stream) return '[stream]';
    return JsonUtils.stringify(data);
  }
}
