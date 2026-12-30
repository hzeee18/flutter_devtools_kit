// ignore_for_file: public_member_api_docs
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'body_collector.dart';
import 'network_dedupe.dart';
import 'network_entry.dart';
import 'network_store.dart';
import 'sim/sim_io.dart';
import 'sim/sim_plan.dart';

/// Global `HttpOverrides` that records every `dart:io` `HttpClient` request.
///
/// Requests already recorded by [DevtoolsDioInterceptor] or
/// [DevtoolsHttpClient] are skipped, see [NetworkDedupe].
class DevtoolsHttpOverrides extends HttpOverrides {
  DevtoolsHttpOverrides._(this._store, this._previous);

  final NetworkStore _store;
  final HttpOverrides? _previous;

  static DevtoolsHttpOverrides? _installed;

  static bool get isInstalled => _installed != null;

  /// Installs the override once. Chains to any previously installed one.
  static void install(NetworkStore store) {
    if (_installed != null) return;
    final overrides = DevtoolsHttpOverrides._(store, HttpOverrides.current);
    _installed = overrides;
    HttpOverrides.global = overrides;
    NetworkDedupe.overridesActive = true;
  }

  /// Restores the previous override (mainly for tests).
  static void uninstall() {
    final current = _installed;
    if (current == null) return;
    if (identical(HttpOverrides.current, current)) {
      HttpOverrides.global = current._previous;
    }
    _installed = null;
    NetworkDedupe.overridesActive = false;
  }

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final inner = _previous?.createHttpClient(context) ?? super.createHttpClient(context);
    return _CapturingHttpClient(inner, _store);
  }

  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) {
    return _previous?.findProxyFromEnvironment(url, environment) ??
        super.findProxyFromEnvironment(url, environment);
  }
}

class _CapturingHttpClient implements HttpClient {
  _CapturingHttpClient(this._inner, this._store);

  final HttpClient _inner;
  final NetworkStore _store;

  /// [open] starts the real request. It is not called when Network Simulation
  /// answers the request itself (offline, forced error, mock), so nothing is
  /// connected or sent.
  Future<HttpClientRequest> _wrap(
    String method,
    Uri uri,
    Future<HttpClientRequest> Function() open,
  ) {
    // Read the zone flag synchronously, in the caller's zone.
    final skipByZone = NetworkDedupe.inSkipZone;
    // A request a higher layer (Dio interceptor, http wrapper) owns was already
    // simulated there; only plain dart:io traffic is simulated here.
    final plan = skipByZone || !_store.shouldCapture(uri) ? null : _store.simPlan(uri, method);
    if (plan != null && plan.skipsNetwork) {
      return Future<HttpClientRequest>.value(
        SimHttpRequest(method, uri, plan, _store, record: true),
      );
    }
    return open().then<HttpClientRequest>(
      (req) => _CapturingRequest(req, _store, skipByZone, plan),
    );
  }

  static Uri _uriOf(String host, int port, String path) {
    try {
      return Uri(scheme: 'http', host: host, port: port).resolve(path);
    } catch (_) {
      return Uri(scheme: 'http', host: host, port: port);
    }
  }

  @override
  Future<HttpClientRequest> open(String method, String host, int port, String path) =>
      _wrap(method, _uriOf(host, port, path), () => _inner.open(method, host, port, path));
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      _wrap(method, url, () => _inner.openUrl(method, url));
  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      _wrap('GET', _uriOf(host, port, path), () => _inner.get(host, port, path));
  @override
  Future<HttpClientRequest> getUrl(Uri url) => _wrap('GET', url, () => _inner.getUrl(url));
  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      _wrap('POST', _uriOf(host, port, path), () => _inner.post(host, port, path));
  @override
  Future<HttpClientRequest> postUrl(Uri url) => _wrap('POST', url, () => _inner.postUrl(url));
  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      _wrap('PUT', _uriOf(host, port, path), () => _inner.put(host, port, path));
  @override
  Future<HttpClientRequest> putUrl(Uri url) => _wrap('PUT', url, () => _inner.putUrl(url));
  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      _wrap('DELETE', _uriOf(host, port, path), () => _inner.delete(host, port, path));
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => _wrap('DELETE', url, () => _inner.deleteUrl(url));
  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      _wrap('PATCH', _uriOf(host, port, path), () => _inner.patch(host, port, path));
  @override
  Future<HttpClientRequest> patchUrl(Uri url) => _wrap('PATCH', url, () => _inner.patchUrl(url));
  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      _wrap('HEAD', _uriOf(host, port, path), () => _inner.head(host, port, path));
  @override
  Future<HttpClientRequest> headUrl(Uri url) => _wrap('HEAD', url, () => _inner.headUrl(url));

  @override
  bool get autoUncompress => _inner.autoUncompress;
  @override
  set autoUncompress(bool value) => _inner.autoUncompress = value;
  @override
  Duration? get connectionTimeout => _inner.connectionTimeout;
  @override
  set connectionTimeout(Duration? value) => _inner.connectionTimeout = value;
  @override
  Duration get idleTimeout => _inner.idleTimeout;
  @override
  set idleTimeout(Duration value) => _inner.idleTimeout = value;
  @override
  int? get maxConnectionsPerHost => _inner.maxConnectionsPerHost;
  @override
  set maxConnectionsPerHost(int? value) => _inner.maxConnectionsPerHost = value;
  @override
  String? get userAgent => _inner.userAgent;
  @override
  set userAgent(String? value) => _inner.userAgent = value;

  @override
  void addCredentials(Uri url, String realm, HttpClientCredentials credentials) =>
      _inner.addCredentials(url, realm, credentials);
  @override
  void addProxyCredentials(
    String host,
    int port,
    String realm,
    HttpClientCredentials credentials,
  ) => _inner.addProxyCredentials(host, port, realm, credentials);
  @override
  set authenticate(Future<bool> Function(Uri url, String scheme, String? realm)? f) =>
      _inner.authenticate = f;
  @override
  set authenticateProxy(
    Future<bool> Function(String host, int port, String scheme, String? realm)? f,
  ) => _inner.authenticateProxy = f;
  @override
  set badCertificateCallback(bool Function(X509Certificate cert, String host, int port)? cb) =>
      _inner.badCertificateCallback = cb;
  @override
  set connectionFactory(
    Future<ConnectionTask<Socket>> Function(Uri url, String? proxyHost, int? proxyPort)? f,
  ) => _inner.connectionFactory = f;
  @override
  set findProxy(String Function(Uri url)? f) => _inner.findProxy = f;
  @override
  set keyLog(Function(String line)? callback) => _inner.keyLog = callback;
  @override
  void close({bool force = false}) => _inner.close(force: force);
}

class _CapturingRequest implements HttpClientRequest {
  _CapturingRequest(this._inner, this._store, this._skipByZone, this._plan)
    : _bodyCollector = BodyCollector(_store.config.maxBodyBytes);

  final HttpClientRequest _inner;
  final NetworkStore _store;
  final bool _skipByZone;

  /// Latency-only simulation (the request itself is real); null otherwise.
  final SimPlan? _plan;
  final BodyCollector _bodyCollector;

  bool _prepared = false;
  bool _skip = false;

  /// Called before the first write/close, while headers are still mutable.
  void _prepare() {
    if (_prepared) return;
    _prepared = true;
    final marked = _inner.headers[NetworkDedupe.markerHeader] != null;
    if (marked) {
      // Strip so the server never sees our internal marker.
      _inner.headers.removeAll(NetworkDedupe.markerHeader);
    }
    _skip = _skipByZone || marked;
  }

  void _capture(List<int> data) {
    if (!_skip) _bodyCollector.add(data);
  }

  Map<String, String> _flatHeaders(HttpHeaders h) {
    final out = <String, String>{};
    h.forEach((name, values) => out[name] = values.join(', '));
    return out;
  }

  @override
  Future<HttpClientResponse> close() async {
    _prepare();
    if (_skip) return _inner.close();
    // Only here is it settled that no higher layer owns this request, so only
    // here may the loss draw run — drawing in `_wrap`, before the marker
    // header exists, rolled a second time for every Dio and http request.
    final plan = _store.simLossDraw(_inner.uri, _inner.method) ?? _plan;
    final entry = _store.begin(
      source: NetworkSource.io,
      method: _inner.method,
      uri: _inner.uri,
      requestHeaders: _flatHeaders(_inner.headers),
      requestBodyRaw: _bodyCollector.total == 0 ? null : _bodyCollector,
      requestBodySize: _bodyCollector.total,
      requestBodyTruncated: _bodyCollector.truncated,
      simulation: plan?.record,
    );
    if (entry == null) return _inner.close();
    try {
      // Delay: before the request goes out.
      if (plan != null) await plan.wait();
      if (plan != null && plan.skipsNetwork) {
        // Dropped: nothing is sent, and the failure is the transport's own.
        final error = plan.ioError(_inner.uri);
        _store.fail(entry, error);
        _inner.abort(error);
        throw error;
      }
      final response = await _inner.close();
      return _CapturingResponse(response, _store, entry, _flatHeaders(response.headers));
    } catch (e) {
      _store.fail(entry, e);
      rethrow;
    }
  }

  @override
  void add(List<int> data) {
    _prepare();
    _capture(data);
    _inner.add(data);
  }

  @override
  Future<void> addStream(Stream<List<int>> stream) {
    _prepare();
    return _inner.addStream(
      stream.map((chunk) {
        _capture(chunk);
        return chunk;
      }),
    );
  }

  @override
  void write(Object? object) {
    _prepare();
    _capture(encoding.encode('$object'));
    _inner.write(object);
  }

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) {
    _prepare();
    _capture(encoding.encode(objects.join(separator)));
    _inner.writeAll(objects, separator);
  }

  @override
  void writeCharCode(int charCode) {
    _prepare();
    _capture(encoding.encode(String.fromCharCode(charCode)));
    _inner.writeCharCode(charCode);
  }

  @override
  void writeln([Object? object = '']) {
    _prepare();
    _capture(encoding.encode('$object\n'));
    _inner.writeln(object);
  }

  @override
  Future<void> flush() {
    _prepare();
    return _inner.flush();
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) => _inner.addError(error, stackTrace);
  @override
  void abort([Object? exception, StackTrace? stackTrace]) => _inner.abort(exception, stackTrace);

  @override
  bool get bufferOutput => _inner.bufferOutput;
  @override
  set bufferOutput(bool value) => _inner.bufferOutput = value;
  @override
  int get contentLength => _inner.contentLength;
  @override
  set contentLength(int value) => _inner.contentLength = value;
  @override
  Encoding get encoding => _inner.encoding;
  @override
  set encoding(Encoding value) => _inner.encoding = value;
  @override
  bool get followRedirects => _inner.followRedirects;
  @override
  set followRedirects(bool value) => _inner.followRedirects = value;
  @override
  int get maxRedirects => _inner.maxRedirects;
  @override
  set maxRedirects(int value) => _inner.maxRedirects = value;
  @override
  bool get persistentConnection => _inner.persistentConnection;
  @override
  set persistentConnection(bool value) => _inner.persistentConnection = value;
  @override
  List<Cookie> get cookies => _inner.cookies;
  @override
  HttpConnectionInfo? get connectionInfo => _inner.connectionInfo;
  @override
  Future<HttpClientResponse> get done => _inner.done;
  @override
  HttpHeaders get headers => _inner.headers;
  @override
  String get method => _inner.method;
  @override
  Uri get uri => _inner.uri;
}

class _CapturingResponse extends Stream<List<int>> implements HttpClientResponse {
  _CapturingResponse(this._inner, this._store, this._entry, Map<String, String> headers)
    : _collector = BodyCollector(_store.config.maxBodyBytes) {
    _contentType = _inner.headers.contentType?.toString();
    _store.responseStarted(
      _entry,
      statusCode: _inner.statusCode,
      statusMessage: _inner.reasonPhrase,
      headers: headers,
    );
  }

  final HttpClientResponse _inner;
  final NetworkStore _store;
  final NetworkEntry _entry;
  final BodyCollector _collector;
  String? _contentType;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final tapped = _inner.transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (data, sink) {
          _collector.add(data);
          sink.add(data);
        },
        handleError: (error, stack, sink) {
          _store.fail(_entry, error);
          sink.addError(error, stack);
        },
        handleDone: (sink) {
          if (_entry.isPending) {
            _store.finish(
              _entry,
              bodyRaw: _collector.total == 0 ? null : _collector,
              contentType: _contentType,
              size: _collector.total,
              truncated: _collector.truncated,
            );
          }
          sink.close();
        },
      ),
    );
    return tapped.listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  }

  @override
  X509Certificate? get certificate => _inner.certificate;
  @override
  HttpClientResponseCompressionState get compressionState => _inner.compressionState;
  @override
  HttpConnectionInfo? get connectionInfo => _inner.connectionInfo;
  @override
  int get contentLength => _inner.contentLength;
  @override
  List<Cookie> get cookies => _inner.cookies;
  @override
  Future<Socket> detachSocket() => _inner.detachSocket();
  @override
  HttpHeaders get headers => _inner.headers;
  @override
  bool get isRedirect => _inner.isRedirect;
  @override
  bool get persistentConnection => _inner.persistentConnection;
  @override
  String get reasonPhrase => _inner.reasonPhrase;
  @override
  Future<HttpClientResponse> redirect([String? method, Uri? url, bool? followLoops]) =>
      _inner.redirect(method, url, followLoops);
  @override
  List<RedirectInfo> get redirects => _inner.redirects;
  @override
  int get statusCode => _inner.statusCode;
}
