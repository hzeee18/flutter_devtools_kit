// ignore_for_file: public_member_api_docs
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../body_collector.dart';
import '../network_dedupe.dart';
import '../network_entry.dart';
import '../network_store.dart';
import 'sim_plan.dart';

/// Minimal in-memory `HttpHeaders` (names are case-insensitive).
class SimHeaders implements HttpHeaders {
  SimHeaders([Map<String, String> initial = const <String, String>{}]) {
    initial.forEach((k, v) => set(k, v));
  }

  final Map<String, List<String>> _map = <String, List<String>>{};

  @override
  List<String>? operator [](String name) => _map[name.toLowerCase()];

  @override
  String? value(String name) {
    final v = _map[name.toLowerCase()];
    if (v == null || v.isEmpty) return null;
    if (v.length > 1) throw HttpException('More than one value for header $name');
    return v.first;
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) =>
      (_map[name.toLowerCase()] ??= <String>[]).add('$value');

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) =>
      _map[name.toLowerCase()] = <String>['$value'];

  @override
  void remove(String name, Object value) => _map[name.toLowerCase()]?.remove('$value');

  @override
  void removeAll(String name) => _map.remove(name.toLowerCase());

  @override
  void forEach(void Function(String name, List<String> values) action) =>
      _map.forEach((k, v) => action(k, List<String>.unmodifiable(v)));

  @override
  void noFolding(String name) {}

  @override
  void clear() => _map.clear();

  DateTime? _date(String name) {
    final v = _map[name]?.firstOrNull;
    if (v == null) return null;
    try {
      return HttpDate.parse(v);
    } catch (_) {
      return null;
    }
  }

  @override
  DateTime? get date => _date('date');
  @override
  set date(DateTime? v) => v == null ? removeAll('date') : set('date', HttpDate.format(v));
  @override
  DateTime? get expires => _date('expires');
  @override
  set expires(DateTime? v) => v == null ? removeAll('expires') : set('expires', HttpDate.format(v));
  @override
  DateTime? get ifModifiedSince => _date('if-modified-since');
  @override
  set ifModifiedSince(DateTime? v) =>
      v == null ? removeAll('if-modified-since') : set('if-modified-since', HttpDate.format(v));

  @override
  String? get host => _map['host']?.firstOrNull?.split(':').first;
  @override
  set host(String? v) => v == null ? removeAll('host') : set('host', v);
  @override
  int? get port {
    final h = _map['host']?.firstOrNull;
    if (h == null || !h.contains(':')) return null;
    return int.tryParse(h.split(':').last);
  }

  @override
  set port(int? v) {}

  @override
  ContentType? get contentType {
    final v = _map['content-type']?.firstOrNull;
    return v == null ? null : ContentType.parse(v);
  }

  @override
  set contentType(ContentType? v) =>
      v == null ? removeAll('content-type') : set('content-type', v.toString());

  @override
  int get contentLength => int.tryParse(_map['content-length']?.firstOrNull ?? '') ?? -1;
  @override
  set contentLength(int v) => v < 0 ? removeAll('content-length') : set('content-length', v);

  @override
  bool get persistentConnection => true;
  @override
  set persistentConnection(bool v) {}

  @override
  bool get chunkedTransferEncoding => false;
  @override
  set chunkedTransferEncoding(bool v) {}
}

/// A made-up `HttpClientResponse` (forced status / mock): a fixed body, no
/// socket behind it.
class SimHttpResponse extends Stream<List<int>> implements HttpClientResponse {
  SimHttpResponse(this._plan) : headers = SimHeaders(_plan.headers);

  final SimPlan _plan;

  @override
  final SimHeaders headers;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final bytes = _plan.bodyBytes;
    return Stream<List<int>>.fromIterable(
      bytes.isEmpty ? const <List<int>>[] : <List<int>>[bytes],
    ).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  }

  @override
  int get statusCode => _plan.statusCode;
  @override
  String get reasonPhrase => _plan.reasonPhrase;
  @override
  int get contentLength => _plan.bodyBytes.length;
  @override
  X509Certificate? get certificate => null;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  HttpConnectionInfo? get connectionInfo => null;
  @override
  List<Cookie> get cookies => const <Cookie>[];
  @override
  Future<Socket> detachSocket() =>
      Future<Socket>.error(UnsupportedError('Simulated response has no socket'));
  @override
  bool get isRedirect => false;
  @override
  bool get persistentConnection => false;
  @override
  Future<HttpClientResponse> redirect([String? method, Uri? url, bool? followLoops]) =>
      Future<HttpClientResponse>.error(UnsupportedError('Simulated response cannot redirect'));
  @override
  List<RedirectInfo> get redirects => const <RedirectInfo>[];
}

/// The request `HttpClient` hands out while a simulation will answer it.
///
/// It never opens a connection: headers and body are collected in memory and,
/// on [close], the entry is recorded (marked simulated), the delay elapses and
/// the planned failure is thrown or the planned response returned.
class SimHttpRequest implements HttpClientRequest {
  SimHttpRequest(this.method, this.uri, this._plan, this._store, {required this.record})
    : _body = BodyCollector(_store.config.maxBodyBytes) {
    _done.future.ignore(); // a failed request must not raise an unhandled error
  }

  @override
  final String method;
  @override
  final Uri uri;

  final SimPlan _plan;
  final NetworkStore _store;
  final BodyCollector _body;

  /// Whether to record an entry (false when a higher layer already did).
  final bool record;

  final Completer<HttpClientResponse> _done = Completer<HttpClientResponse>();
  Future<HttpClientResponse>? _closing;

  @override
  final SimHeaders headers = SimHeaders();

  Map<String, String> _flat() {
    final out = <String, String>{};
    headers.forEach((name, values) => out[name] = values.join(', '));
    return out;
  }

  @override
  Future<HttpClientResponse> close() => _closing ??= _run();

  Future<HttpClientResponse> _run() async {
    final marked = headers[NetworkDedupe.markerHeader] != null;
    headers.removeAll(NetworkDedupe.markerHeader);
    NetworkEntry? entry;
    if (record && !marked) {
      entry = _store.begin(
        source: NetworkSource.io,
        method: method,
        uri: uri,
        requestHeaders: _flat(),
        requestBodyRaw: _body.total == 0 ? null : _body,
        requestBodySize: _body.total,
        requestBodyTruncated: _body.truncated,
        simulation: _plan.record,
      );
    }
    try {
      await _plan.wait(); // delay: before anything else happens
      if (_plan.isTransportFailure) {
        final error = _plan.ioError(uri);
        if (entry != null) _store.fail(entry, '${SimErrors.tag} $error');
        throw error;
      }
      if (entry != null) {
        _store.complete(
          entry,
          statusCode: _plan.statusCode,
          statusMessage: _plan.reasonPhrase,
          headers: _plan.headers,
          body: _plan.body,
          contentType: _plan.headers['content-type'],
          size: _plan.bodyBytes.length,
        );
      }
      final response = SimHttpResponse(_plan);
      _done.complete(response);
      return response;
    } catch (e, st) {
      if (!_done.isCompleted) _done.completeError(e, st);
      rethrow;
    }
  }

  void _capture(List<int> data) => _body.add(data);

  @override
  void add(List<int> data) => _capture(data);

  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.forEach(_capture);

  @override
  void write(Object? object) => _capture(encoding.encode('$object'));
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _capture(encoding.encode(objects.join(separator)));
  @override
  void writeCharCode(int charCode) => _capture(encoding.encode(String.fromCharCode(charCode)));
  @override
  void writeln([Object? object = '']) => _capture(encoding.encode('$object\n'));

  @override
  Future<void> flush() => Future<void>.value();
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    if (!_done.isCompleted) {
      _done.completeError(exception ?? const HttpException('Request aborted'), stackTrace);
    }
  }

  @override
  bool bufferOutput = true;
  @override
  int contentLength = -1;
  @override
  Encoding encoding = utf8;
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  bool persistentConnection = true;
  @override
  final List<Cookie> cookies = <Cookie>[];
  @override
  HttpConnectionInfo? get connectionInfo => null;
  @override
  Future<HttpClientResponse> get done => _done.future;
}
