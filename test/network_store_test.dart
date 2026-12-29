import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Uri u(String s) => Uri.parse(s);

  group('NetworkStore', () {
    test('records begin/complete with duration and size', () {
      final store = NetworkStore();
      final e = store.begin(
        source: NetworkSource.dio,
        method: 'get',
        uri: u('https://api.test/users'),
      )!;
      expect(e.method, 'GET');
      expect(e.isPending, isTrue);
      store.complete(e, statusCode: 200, body: '{"a":1}', size: 7);
      expect(e.isPending, isFalse);
      expect(e.statusCode, 200);
      expect(e.responseSize, 7);
      expect(e.duration, isNotNull);
      expect(store.length, 1);
    });

    test('ring buffer keeps only maxEntries newest', () {
      final store = NetworkStore(config: const NetworkConfig(maxEntries: 3));
      for (var i = 0; i < 5; i++) {
        store.begin(source: NetworkSource.io, method: 'GET', uri: u('https://a.test/$i'));
      }
      expect(store.entries.map((e) => e.uri.path), <String>['/2', '/3', '/4']);
      store.configure(const NetworkConfig(maxEntries: 2));
      expect(store.length, 2);
    });

    test('failedCount counts transport errors and status >= 400', () {
      final store = NetworkStore();
      final ok = store.begin(source: NetworkSource.io, method: 'GET', uri: u('https://a.test/ok'))!;
      final bad = store.begin(
        source: NetworkSource.io,
        method: 'GET',
        uri: u('https://a.test/bad'),
      )!;
      final boom = store.begin(
        source: NetworkSource.io,
        method: 'GET',
        uri: u('https://a.test/x'),
      )!;
      store.complete(ok, statusCode: 204);
      store.complete(bad, statusCode: 500);
      store.fail(boom, 'SocketException');
      expect(store.failedCount, 2);
      expect(boom.hasFailed, isTrue);
    });

    test('ignoreUrl skips capture', () {
      final store = NetworkStore(config: NetworkConfig(ignoreUrl: (uri) => uri.host == 'img.test'));
      expect(
        store.begin(source: NetworkSource.io, method: 'GET', uri: u('https://img.test/a.png')),
        isNull,
      );
      expect(store.length, 0);
    });

    test('masks sensitive headers by default, case-insensitively', () {
      final store = NetworkStore();
      final e = store.begin(
        source: NetworkSource.http,
        method: 'GET',
        uri: u('https://a.test'),
        requestHeaders: {'Authorization': 'Bearer abc', 'Cookie': 'sid=1', 'Accept': 'json'},
      )!;
      store.responseStarted(e, statusCode: 200, headers: {'Set-Cookie': 'x=1', 'X-Id': '7'});
      expect(e.requestHeaders['Authorization'], '***');
      expect(e.requestHeaders['Cookie'], '***');
      expect(e.requestHeaders['Accept'], 'json');
      expect(e.responseHeaders['Set-Cookie'], '***');
      expect(e.responseHeaders['X-Id'], '7');
    });

    test('masking can be disabled or extended', () {
      final off = NetworkStore(config: const NetworkConfig(maskSensitiveHeaders: false));
      final a = off.begin(
        source: NetworkSource.http,
        method: 'GET',
        uri: u('https://a.test'),
        requestHeaders: {'Authorization': 'Bearer abc'},
      )!;
      expect(a.requestHeaders['Authorization'], 'Bearer abc');

      final custom = NetworkStore(
        config: const NetworkConfig(sensitiveHeaders: {'x-secret'}, maskValue: '[hidden]'),
      );
      final b = custom.begin(
        source: NetworkSource.http,
        method: 'GET',
        uri: u('https://a.test'),
        requestHeaders: {'X-Secret': 's', 'Authorization': 'kept'},
      )!;
      expect(b.requestHeaders['X-Secret'], '[hidden]');
      expect(b.requestHeaders['Authorization'], 'kept');
    });
  });

  group('CurlBuilder', () {
    NetworkEntry entry(String method, {Map<String, String>? headers, String? body}) => NetworkEntry(
      id: 1,
      source: NetworkSource.dio,
      method: method,
      uri: u('https://api.test/a?x=1'),
      startedAt: DateTime(2026),
      requestHeaders: headers ?? const {},
      requestBody: body,
    );

    test('GET has no -X and no body', () {
      final c = CurlBuilder.build(entry('GET', headers: {'Accept': 'application/json'}));
      expect(c, startsWith('curl'));
      expect(c, isNot(contains('-X')));
      expect(c, contains("'https://api.test/a?x=1'"));
      expect(c, contains("-H 'Accept: application/json'"));
      expect(c, isNot(contains('--data-raw')));
    });

    test('POST has -X and escaped single quotes in body', () {
      final c = CurlBuilder.build(entry('POST', body: "{\"n\":\"it's\"}"));
      expect(c, contains('-X POST'));
      expect(c, contains("--data-raw '{\"n\":\"it'\\''s\"}'"));
    });

    test('masked headers stay masked in cURL', () {
      final store = NetworkStore();
      final e = store.begin(
        source: NetworkSource.dio,
        method: 'GET',
        uri: u('https://a.test'),
        requestHeaders: {'Authorization': 'Bearer secret'},
      )!;
      final c = CurlBuilder.build(e);
      expect(c, contains('Authorization: ***'));
      expect(c, isNot(contains('secret')));
    });
  });
}
