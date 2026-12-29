import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

/// Real loopback server: proves each request is recorded exactly once and
/// that the internal marker header never reaches the wire.
void main() {
  late HttpServer server;
  late Uri base;
  late List<HttpHeaders> seenHeaders;
  late List<String> seenBodies;

  setUp(() async {
    Devtools.reset();
    Devtools.init(); // installs the dart:io capture
    seenHeaders = <HttpHeaders>[];
    seenBodies = <String>[];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    server.listen((req) async {
      seenHeaders.add(req.headers);
      seenBodies.add(await utf8.decoder.bind(req).join());
      final m = RegExp(r'^/status/(\d+)$').firstMatch(req.uri.path);
      req.response
        ..statusCode = m == null ? 200 : int.parse(m.group(1)!)
        ..headers.contentType = ContentType.json
        ..write('{"ok":true}');
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    Devtools.reset();
  });

  test('plain dart:io request is captured once (source io)', () async {
    final client = HttpClient();
    final req = await client.getUrl(base.resolve('/plain'));
    final res = await req.close();
    await res.drain<void>();
    client.close();

    final entries = Devtools.network.entries;
    expect(entries, hasLength(1));
    expect(entries.single.source, NetworkSource.io);
    expect(entries.single.statusCode, 200);
    expect(entries.single.responseBody, '{"ok":true}');
    expect(entries.single.isPending, isFalse);
  });

  test('io capture records request body and masks Authorization', () async {
    final client = HttpClient();
    final req = await client.postUrl(base.resolve('/post'));
    req.headers.set('Authorization', 'Bearer top-secret');
    req.headers.contentType = ContentType.json;
    req.write('{"name":"x"}');
    final res = await req.close();
    await res.drain<void>();
    client.close();

    final e = Devtools.network.entries.single;
    expect(e.method, 'POST');
    expect(e.requestBody, '{"name":"x"}');
    expect(e.requestHeaders['authorization'], '***');
    // The server still got the real value.
    expect(seenHeaders.single.value('authorization'), 'Bearer top-secret');
    expect(seenBodies.single, '{"name":"x"}');
  });

  test('unwrapped package:http client falls to the io layer (once)', () async {
    final client = http.Client();
    await client.get(base.resolve('/raw'));
    client.close();
    final entries = Devtools.network.entries;
    expect(entries, hasLength(1));
    expect(entries.single.source, NetworkSource.io);
  });

  test('DevtoolsHttpClient request is recorded once, as http (zone flag)', () async {
    final client = DevtoolsHttpClient();
    final res = await client.get(base.resolve('/wrapped'), headers: {'X-Test': '1'});
    client.close();

    expect(res.statusCode, 200);
    final entries = Devtools.network.entries;
    expect(entries, hasLength(1));
    expect(entries.single.source, NetworkSource.http);
    expect(entries.single.responseBody, '{"ok":true}');
    expect(entries.single.requestHeaders['X-Test'], '1');
  });

  test('Dio + interceptor is recorded once, as dio, marker never sent', () async {
    final dio = Dio(BaseOptions(baseUrl: base.toString()))
      ..interceptors.add(DevtoolsDioInterceptor());
    final res = await dio.get<dynamic>('/dio', queryParameters: {'q': '1'});

    expect(res.statusCode, 200);
    final entries = Devtools.network.entries;
    expect(entries, hasLength(1));
    final e = entries.single;
    expect(e.source, NetworkSource.dio);
    expect(e.uri.query, 'q=1');
    expect(e.responseBody, contains('ok'));
    expect(
      e.requestHeaders.keys.map((k) => k.toLowerCase()),
      isNot(contains(NetworkDedupe.markerHeader)),
    );
    // Stripped before the first byte left the process.
    expect(seenHeaders.single.value(NetworkDedupe.markerHeader), isNull);
    dio.close();
  });

  test('Dio 500 is recorded with status and counts as failed', () async {
    final dio = Dio(BaseOptions(baseUrl: base.toString()))
      ..interceptors.add(DevtoolsDioInterceptor());
    await expectLater(dio.get<dynamic>('/status/500'), throwsA(isA<DioException>()));
    final e = Devtools.network.entries.single;
    expect(e.source, NetworkSource.dio);
    expect(e.statusCode, 500);
    expect(e.isError, isTrue);
    expect(Devtools.network.failedCount, 1);
    dio.close();
  });

  test('connection failure is recorded as failed (once)', () async {
    final dio = Dio(BaseOptions(baseUrl: base.toString()))
      ..interceptors.add(DevtoolsDioInterceptor());
    await server.close(force: true);
    await expectLater(dio.get<dynamic>('/gone'), throwsA(isA<DioException>()));
    final entries = Devtools.network.entries;
    expect(entries, hasLength(1));
    expect(entries.single.hasFailed, isTrue);
    dio.close();
  });

  test('Dio does not add the marker when dart:io capture is off', () async {
    DevtoolsHttpOverrides.uninstall();
    final dio = Dio(BaseOptions(baseUrl: base.toString()))
      ..interceptors.add(DevtoolsDioInterceptor());
    await dio.get<dynamic>('/nocapture');
    expect(Devtools.network.entries, hasLength(1));
    expect(Devtools.network.entries.single.source, NetworkSource.dio);
    expect(seenHeaders.single.value(NetworkDedupe.markerHeader), isNull);
    dio.close();
  });

  test('NetworkDedupe zone flag is visible only inside runSkipped', () {
    expect(NetworkDedupe.inSkipZone, isFalse);
    NetworkDedupe.runSkipped(() => expect(NetworkDedupe.inSkipZone, isTrue));
    expect(NetworkDedupe.inSkipZone, isFalse);
  });
}
