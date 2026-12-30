import 'dart:convert';
import 'dart:io' show SocketException;
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/devtools.dart';
import 'network_dedupe.dart';
import 'network_entry.dart';
import 'network_store.dart';
import 'sim/sim_plan.dart';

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
    // Kit off (release): pass through, touch nothing.
    if (!Devtools.enabled) return handler.next(options);
    final headers = _flatten(options.headers);
    final ct = options.contentType;
    if (ct != null && !headers.keys.any((k) => k.toLowerCase() == 'content-type')) {
      headers['content-type'] = ct;
    }
    // Structured bodies are kept as they are; text is produced on display.
    final body = _bodyOf(options.data);
    // Network Simulation: null (and allocation-free) unless it is on.
    // The interceptor owns this request's entry, so the loss draw happens here
    // and nowhere else; a drop wins over whatever effect was configured.
    final plan =
        _s.simLossDraw(options.uri, options.method) ?? _s.simPlan(options.uri, options.method);
    final entry = _s.begin(
      source: NetworkSource.dio,
      method: options.method,
      uri: options.uri,
      requestHeaders: headers,
      requestBody: body is String ? body : null,
      requestBodyRaw: body is String ? null : body,
      simulation: plan?.record,
    );
    if (entry != null) {
      options.extra[_extraKey] = entry;
      if (plan != null) {
        _simulate(plan, entry, options, handler);
        return;
      }
      // Tell the dart:io capture layer to skip this request. It strips the
      // header before anything is written, so the server never receives it.
      if (NetworkDedupe.overridesActive) {
        options.headers[NetworkDedupe.markerHeader] = '1';
      }
    }
    handler.next(options);
  }

  /// Network Simulation. The delay comes first (before the request goes out),
  /// then either the request proceeds, or it is failed / answered here
  /// without touching the network. Failures are real `DioException`s of the
  /// type Dio itself would use, sent through the remaining interceptors.
  Future<void> _simulate(
    SimPlan plan,
    NetworkEntry entry,
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    await plan.wait();
    if (!plan.skipsNetwork) {
      // Delay only: the real request goes on (and `dart:io` skips it).
      if (NetworkDedupe.overridesActive) {
        options.headers[NetworkDedupe.markerHeader] = '1';
      }
      handler.next(options);
      return;
    }
    if (plan.isTransportFailure) {
      final DioException err;
      switch (plan.outcome) {
        case SimOutcome.connectionTimeout:
          final t = options.connectTimeout ?? const Duration(seconds: 30);
          err = DioException.connectionTimeout(
            timeout: t,
            requestOptions: options,
            error: SimErrors.ioError(plan.outcome, options.uri, timeout: t),
          );
        case SimOutcome.receiveTimeout:
          final t = options.receiveTimeout ?? const Duration(seconds: 60);
          err = DioException.receiveTimeout(
            timeout: t,
            requestOptions: options,
            error: SimErrors.ioError(plan.outcome, options.uri, timeout: t),
          );
        default:
          final socket = plan.ioError(options.uri);
          err = DioException.connectionError(
            requestOptions: options,
            reason: socket is SocketException ? socket.message : '$socket',
            error: socket,
          );
      }
      _s.fail(entry, '${SimErrors.tag} ${err.type.name}: ${err.message ?? err.error ?? ''}');
      handler.reject(err, true);
      return;
    }
    // Forced status or mock: a real Response, as if the server had sent it.
    final status = plan.statusCode;
    _s.complete(
      entry,
      statusCode: status,
      statusMessage: plan.reasonPhrase,
      headers: plan.headers,
      body: plan.body,
      contentType: plan.headers['content-type'],
      size: plan.bodyBytes.length,
    );
    final response = Response<dynamic>(
      requestOptions: options,
      statusCode: status,
      statusMessage: plan.reasonPhrase,
      headers: Headers.fromMap(<String, List<String>>{
        for (final e in plan.headers.entries) e.key.toLowerCase(): <String>[e.value],
      }),
      data: _simData(options, plan),
    );
    if (options.validateStatus(status)) {
      handler.resolve(response, true);
    } else {
      handler.reject(
        DioException.badResponse(statusCode: status, requestOptions: options, response: response),
        true,
      );
    }
  }

  /// The body in the shape Dio would hand back for the request's `responseType`.
  static Object? _simData(RequestOptions options, SimPlan plan) {
    switch (options.responseType) {
      case ResponseType.bytes:
        return Uint8List.fromList(plan.bodyBytes);
      case ResponseType.stream:
        return ResponseBody.fromBytes(
          plan.bodyBytes,
          plan.statusCode,
          headers: <String, List<String>>{
            for (final e in plan.headers.entries) e.key.toLowerCase(): <String>[e.value],
          },
        );
      case ResponseType.plain:
        return plan.body;
      case ResponseType.json:
        if (plan.body.trim().isEmpty) return null;
        try {
          return jsonDecode(plan.body);
        } catch (_) {
          return plan.body;
        }
    }
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _complete(response);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final entry = err.requestOptions.extra[_extraKey];
    // A simulated failure / response was already recorded when it was made.
    if (entry is NetworkEntry && !(entry.isSimulated && !entry.isPending)) {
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
    if (entry.isSimulated && !entry.isPending) return; // already recorded by _simulate
    final body = _bodyOf(response.data);
    final headers = <String, String>{
      for (final e in response.headers.map.entries) e.key: e.value.join(', '),
    };
    // No encoding here: keep the decoded object, size from content-length.
    _s.complete(
      entry,
      statusCode: response.statusCode ?? 0,
      statusMessage: response.statusMessage,
      headers: headers,
      bodyRaw: body,
      contentType: response.headers.value('content-type'),
      size: int.tryParse(response.headers.value('content-length') ?? ''),
    );
  }

  static Map<String, String> _flatten(Map<String, dynamic> headers) => <String, String>{
    for (final e in headers.entries) e.key: '${e.value}',
  };

  /// Text for the cheap cases, otherwise the object itself (no encoding).
  static Object? _bodyOf(Object? data) {
    if (data == null) return null;
    if (data is FormData) {
      final fields = data.fields.map((e) => '${e.key}=${e.value}').join('&');
      final files = data.files.map((e) => '${e.key}=<file ${e.value.filename}>').join('&');
      return '[FormData] ${[fields, files].where((s) => s.isNotEmpty).join('&')}';
    }
    if (data is List<int>) return '[binary ${data.length} bytes]';
    if (data is Stream) return '[stream]';
    return data;
  }
}
