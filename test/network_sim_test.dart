import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
// Plain `test` only: a widget binding would replace the HttpOverrides under test.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Dio adapter that answers like a server and counts how often it is reached.
class _CountingAdapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      '{"real":true}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late HttpServer server;
  late Uri base;
  late int hits;

  NetworkSimStore sim() => Devtools.networkSim;

  void simOn(SimRules rules) => sim()
    ..update(rules)
    ..setEnabled(true);

  Dio dioWith(_CountingAdapter a) => Dio(BaseOptions(baseUrl: base.toString()))
    ..httpClientAdapter = a
    ..interceptors.add(DevtoolsDioInterceptor());

  setUp(() async {
    Devtools.reset();
    Devtools.init(); // installs the dart:io capture
    hits = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    server.listen((req) async {
      hits++;
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write('{"real":true}');
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    Devtools.reset();
  });

  group('store', () {
    test('off by default: no plan, nothing active', () {
      expect(sim().enabled, isFalse);
      expect(sim().active.value, isFalse);
      expect(sim().rules.anyActive, isFalse);
      expect(sim().plan(base, 'GET'), isNull);
    });

    test('master off means no plan even with rules set', () {
      sim().update(const SimRules(offline: true));
      expect(sim().plan(base, 'GET'), isNull);
      sim().setEnabled(true);
      expect(sim().plan(base, 'GET')!.outcome, SimOutcome.offline);
    });

    test('offline wins and has no latency; delay alone is a non-terminal plan', () {
      simOn(const SimRules(offline: true, delay: SimDelayRule(enabled: true)));
      final p = sim().plan(base, 'GET')!;
      expect(p.outcome, SimOutcome.offline);
      expect(p.hasDelay, isFalse);

      sim().update(const SimRules(delay: SimDelayRule(enabled: true)));
      final d = sim().plan(base, 'GET')!;
      expect(d.outcome, SimOutcome.none);
      expect(d.skipsNetwork, isFalse);
      expect(d.delay, const Duration(milliseconds: 500));
    });

    test('jitter stays within +-jitter and is not constant', () {
      final s = NetworkSimStore(random: Random(7))
        ..update(
          const SimRules(
            delay: SimDelayRule(
              enabled: true,
              delay: Duration(milliseconds: 100),
              jitter: Duration(milliseconds: 50),
            ),
          ),
        )
        ..setEnabled(true);
      final ms = <int>{for (var i = 0; i < 40; i++) s.plan(base, 'GET')!.delay.inMilliseconds};
      expect(ms.every((v) => v >= 50 && v <= 150), isTrue);
      expect(ms.length, greaterThan(5));
    });

    test('forced error and mock are mutually exclusive', () {
      sim().update(const SimRules(error: SimErrorRule(enabled: true)));
      sim().update(sim().rules.copyWith(mock: const SimMockRule(enabled: true)));
      expect(sim().rules.mock.enabled, isTrue);
      expect(sim().rules.error.enabled, isFalse);
    });

    test('runExempt suspends simulation (requests the kit itself makes)', () {
      simOn(const SimRules(offline: true));
      expect(NetworkSimStore.runExempt(() => sim().plan(base, 'GET')), isNull);
      expect(sim().plan(base, 'GET'), isNotNull);
    });

    test('config defaults seed the state on first init', () {
      Devtools.reset();
      Devtools.init(
        const DevtoolsConfig(
          networkSim: NetworkSimConfig(enabled: true, rules: SimRules(offline: true)),
        ),
      );
      expect(sim().enabled, isTrue);
      expect(sim().active.value, isTrue);
      expect(sim().rules.offline, isTrue);
    });
  });

  group('delay', () {
    const delay = SimRules(delay: SimDelayRule(enabled: true, delay: Duration(milliseconds: 250)));

    test('Dio waits, then the real request goes through', () async {
      simOn(delay);
      final a = _CountingAdapter();
      final dio = dioWith(a);
      final sw = Stopwatch()..start();
      final res = await dio.get<dynamic>('/x');
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(240));
      expect(res.statusCode, 200);
      expect(a.calls, 1);
      final e = Devtools.network.entries.single;
      expect(e.simulation!.delay, const Duration(milliseconds: 250));
      expect(e.simulation!.outcome, SimOutcome.none);
      expect(e.statusCode, 200);
      dio.close();
    });

    test('package:http waits, then the real request goes through', () async {
      simOn(delay);
      var calls = 0;
      final client = DevtoolsHttpClient(
        MockClient((_) async {
          calls++;
          return http.Response('{"real":true}', 200);
        }),
      );
      final sw = Stopwatch()..start();
      final res = await client.get(base.resolve('/x'));
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(240));
      expect(res.statusCode, 200);
      expect(calls, 1);
      expect(Devtools.network.entries.single.simulation!.delay, isNotNull);
    });

    test('dart:io waits, then the real request goes through (recorded once)', () async {
      simOn(delay);
      final client = HttpClient();
      final sw = Stopwatch()..start();
      final req = await client.getUrl(base.resolve('/x'));
      final res = await req.close();
      await res.drain<void>();
      client.close();
      expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(240));
      expect(hits, 1);
      final e = Devtools.network.entries.single;
      expect(e.source, NetworkSource.io);
      expect(e.simulation!.delay, const Duration(milliseconds: 250));
    });

    test('a Dio request delayed once is not delayed again by the io layer', () async {
      simOn(delay);
      final dio = Dio(BaseOptions(baseUrl: base.toString()))
        ..interceptors.add(DevtoolsDioInterceptor());
      final sw = Stopwatch()..start();
      await dio.get<dynamic>('/x');
      expect(sw.elapsedMilliseconds, inInclusiveRange(240, 480));
      expect(Devtools.network.entries, hasLength(1));
      expect(hits, 1);
      dio.close();
    });
  });

  group('forced error', () {
    SimRules kind(SimErrorKind k, {int status = 500, String body = ''}) => SimRules(
      error: SimErrorRule(enabled: true, kind: k, statusCode: status, body: body),
    );

    test('Dio: correct DioExceptionType per kind, network never reached', () async {
      final a = _CountingAdapter();
      final dio = dioWith(a);
      final expected = <SimErrorKind, DioExceptionType>{
        SimErrorKind.connectionTimeout: DioExceptionType.connectionTimeout,
        SimErrorKind.receiveTimeout: DioExceptionType.receiveTimeout,
        SimErrorKind.connectionRefused: DioExceptionType.connectionError,
        SimErrorKind.noRoute: DioExceptionType.connectionError,
      };
      for (final e in expected.entries) {
        simOn(kind(e.key));
        await expectLater(
          dio.get<dynamic>('/x'),
          throwsA(isA<DioException>().having((x) => x.type, 'type', e.value)),
        );
      }
      // Socket-level kinds carry a real SocketException as the cause.
      simOn(kind(SimErrorKind.connectionRefused));
      try {
        await dio.get<dynamic>('/x');
        fail('should throw');
      } on DioException catch (e) {
        expect(e.error, isA<SocketException>());
        expect((e.error! as SocketException).osError?.message, 'Connection refused');
      }
      expect(a.calls, 0);
      dio.close();
    });

    test('Dio: forced status is a badResponse with the body', () async {
      simOn(kind(SimErrorKind.status, status: 503, body: '{"msg":"down"}'));
      final a = _CountingAdapter();
      final dio = dioWith(a);
      try {
        await dio.get<dynamic>('/x');
        fail('should throw');
      } on DioException catch (e) {
        expect(e.type, DioExceptionType.badResponse);
        expect(e.response!.statusCode, 503);
        expect(e.response!.data, {'msg': 'down'});
      }
      expect(a.calls, 0);
      final entry = Devtools.network.entries.single;
      expect(entry.statusCode, 503);
      expect(entry.simulation!.outcome, SimOutcome.status);
      dio.close();
    });

    test('Dio: forced 2xx-ish status passes validateStatus and resolves', () async {
      simOn(kind(SimErrorKind.status, status: 404));
      final dio = dioWith(_CountingAdapter());
      final res = await dio.get<dynamic>('/x', options: Options(validateStatus: (_) => true));
      expect(res.statusCode, 404);
      dio.close();
    });

    test('package:http: SocketException (+ClientException) / TimeoutException / status', () async {
      var calls = 0;
      final client = DevtoolsHttpClient(
        MockClient((_) async {
          calls++;
          return http.Response('real', 200);
        }),
      );
      simOn(kind(SimErrorKind.connectionRefused));
      await expectLater(
        client.get(base.resolve('/x')),
        throwsA(allOf(isA<SocketException>(), isA<http.ClientException>())),
      );
      simOn(kind(SimErrorKind.noRoute));
      await expectLater(client.get(base.resolve('/x')), throwsA(isA<SocketException>()));
      simOn(kind(SimErrorKind.connectionTimeout));
      await expectLater(client.get(base.resolve('/x')), throwsA(isA<TimeoutException>()));
      simOn(kind(SimErrorKind.receiveTimeout));
      await expectLater(client.get(base.resolve('/x')), throwsA(isA<TimeoutException>()));
      simOn(kind(SimErrorKind.status, status: 429, body: 'slow down'));
      final res = await client.get(base.resolve('/x'));
      expect(res.statusCode, 429);
      expect(res.body, 'slow down');
      expect(calls, 0);
      expect(Devtools.network.entries, hasLength(5));
    });

    test('dart:io: SocketException / TimeoutException / status, server never hit', () async {
      final client = HttpClient();
      Future<HttpClientResponse> go() async => (await client.getUrl(base.resolve('/x'))).close();

      simOn(kind(SimErrorKind.connectionRefused));
      await expectLater(go(), throwsA(isA<SocketException>()));
      simOn(kind(SimErrorKind.noRoute));
      await expectLater(go(), throwsA(isA<SocketException>()));
      simOn(kind(SimErrorKind.connectionTimeout));
      await expectLater(go(), throwsA(isA<TimeoutException>()));
      simOn(kind(SimErrorKind.receiveTimeout));
      await expectLater(go(), throwsA(isA<TimeoutException>()));
      simOn(kind(SimErrorKind.status, status: 502, body: 'bad gw'));
      final res = await go();
      expect(res.statusCode, 502);
      expect(await utf8.decoder.bind(res).join(), 'bad gw');
      client.close();
      expect(hits, 0);
      final entries = Devtools.network.entries;
      expect(entries, hasLength(5));
      expect(entries.every((e) => e.source == NetworkSource.io && e.isSimulated), isTrue);
    });
  });

  group('offline', () {
    test('fails every path at once with a "failed host lookup" socket error', () async {
      simOn(const SimRules(offline: true, delay: SimDelayRule(enabled: true)));
      final a = _CountingAdapter();
      final dio = dioWith(a);
      final sw = Stopwatch()..start();

      try {
        await dio.get<dynamic>('/x');
        fail('should throw');
      } on DioException catch (e) {
        expect(e.type, DioExceptionType.connectionError);
        expect((e.error! as SocketException).message, contains('Failed host lookup'));
      }
      final client = DevtoolsHttpClient(MockClient((_) async => http.Response('real', 200)));
      await expectLater(client.get(base.resolve('/x')), throwsA(isA<SocketException>()));
      final io = HttpClient();
      await expectLater(
        (await io.getUrl(base.resolve('/x'))).close(),
        throwsA(isA<SocketException>()),
      );
      io.close();
      // Offline never waits for the configured delay (500 ms x 3 would show).
      expect(sw.elapsedMilliseconds, lessThan(1200));
      expect(a.calls, 0);
      expect(hits, 0);
      final entries = Devtools.network.entries;
      expect(entries.map((e) => e.source), [
        NetworkSource.dio,
        NetworkSource.http,
        NetworkSource.io,
      ]);
      expect(entries.every((e) => e.simulation!.outcome == SimOutcome.offline), isTrue);
      expect(entries.every((e) => e.hasFailed), isTrue);
      dio.close();
    });
  });

  group('mock', () {
    const mock = SimRules(
      mock: SimMockRule(
        enabled: true,
        statusCode: 201,
        headers: {'X-Mock': 'yes'},
        body: '{"id":7,"name":"mocked"}',
      ),
    );

    test('Dio returns decoded JSON, status and headers without the network', () async {
      simOn(mock);
      final a = _CountingAdapter();
      final dio = dioWith(a);
      final res = await dio.get<dynamic>('/x');
      expect(res.statusCode, 201);
      expect(res.data, {'id': 7, 'name': 'mocked'});
      expect(res.headers.value('x-mock'), 'yes');
      expect(a.calls, 0);
      dio.close();
    });

    test('package:http returns the body, status and headers', () async {
      simOn(mock);
      var calls = 0;
      final client = DevtoolsHttpClient(
        MockClient((_) async {
          calls++;
          return http.Response('real', 200);
        }),
      );
      final res = await client.get(base.resolve('/x'));
      expect(res.statusCode, 201);
      expect(jsonDecode(res.body), {'id': 7, 'name': 'mocked'});
      expect(res.headers['x-mock'], 'yes');
      expect(res.headers['content-type'], contains('application/json'));
      expect(calls, 0);
    });

    test('dart:io returns the body, status and headers; server never hit', () async {
      simOn(mock);
      final client = HttpClient();
      final req = await client.postUrl(base.resolve('/x'))
        ..headers.set('authorization', 'Bearer t')
        ..write('{"in":1}');
      final res = await req.close();
      expect(res.statusCode, 201);
      expect(res.headers.value('x-mock'), 'yes');
      expect(jsonDecode(await utf8.decoder.bind(res).join()), {'id': 7, 'name': 'mocked'});
      client.close();
      expect(hits, 0);
      final e = Devtools.network.entries.single;
      expect(e.requestBody, '{"in":1}');
      expect(e.requestHeaders['authorization'], '***'); // still masked
      expect(e.responseBody, '{"id":7,"name":"mocked"}');
    });
  });

  group('recording', () {
    test('simulated entries are marked, with the rule that applied', () async {
      simOn(
        const SimRules(
          delay: SimDelayRule(enabled: true, delay: Duration(milliseconds: 20)),
          error: SimErrorRule(enabled: true, statusCode: 500),
        ),
      );
      final dio = dioWith(_CountingAdapter());
      await expectLater(dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
      final e = Devtools.network.entries.single;
      expect(e.isSimulated, isTrue);
      expect(e.simulation!.outcome, SimOutcome.status);
      expect(e.simulation!.statusCode, 500);
      expect(e.simulation!.delay, const Duration(milliseconds: 20));
      expect(Devtools.network.failedCount, 1);
      dio.close();
    });

    test('a simulated transport failure carries the [simulated] tag', () async {
      simOn(const SimRules(offline: true));
      final client = DevtoolsHttpClient(MockClient((_) async => http.Response('', 200)));
      await expectLater(client.get(base.resolve('/x')), throwsA(isA<SocketException>()));
      expect(Devtools.network.entries.single.error, contains(SimErrors.tag));
    });

    test('real requests stay unmarked', () async {
      final dio = dioWith(_CountingAdapter());
      await dio.get<dynamic>('/x');
      expect(Devtools.network.entries.single.simulation, isNull);
      expect(Devtools.network.entries.single.isSimulated, isFalse);
      dio.close();
    });
  });

  group('master switch off and the disabled kit', () {
    test('master off: zero interference on all three paths', () async {
      sim().update(
        const SimRules(
          offline: true,
          delay: SimDelayRule(enabled: true, delay: Duration(seconds: 5)),
        ),
      ); // rules set, master left off
      final a = _CountingAdapter();
      final dio = dioWith(a);
      final sw = Stopwatch()..start();
      await dio.get<dynamic>('/x');
      final client = DevtoolsHttpClient(MockClient((_) async => http.Response('real', 200)));
      expect((await client.get(base.resolve('/x'))).body, 'real');
      final io = HttpClient();
      final res = await (await io.getUrl(base.resolve('/x'))).close();
      await res.drain<void>();
      io.close();
      expect(sw.elapsedMilliseconds, lessThan(2000));
      expect(a.calls, 1);
      expect(hits, 1);
      expect(Devtools.network.entries.every((e) => e.simulation == null), isTrue);
      dio.close();
    });

    test('requests inside NetworkSimStore.runExempt are untouched', () async {
      simOn(const SimRules(offline: true));
      final a = _CountingAdapter();
      final dio = dioWith(a);
      final res = await NetworkSimStore.runExempt(() => dio.get<dynamic>('/x'));
      expect(res.statusCode, 200);
      expect(a.calls, 1);
      dio.close();
    });

    test('release / disabled: no interception, no delay, nothing recorded', () async {
      Devtools.debugReleaseModeOverride = true;
      Devtools.init(); // release: stays off
      expect(Devtools.enabled, isFalse);
      // Even if someone flips the store on, the disabled kit ignores it.
      sim().update(
        const SimRules(
          offline: true,
          delay: SimDelayRule(enabled: true, delay: Duration(seconds: 5)),
        ),
      );
      sim().setEnabled(true);
      expect(Devtools.network.simPlan(base, 'GET'), isNull);

      final a = _CountingAdapter();
      final dio = dioWith(a);
      final sw = Stopwatch()..start();
      final res = await dio.get<dynamic>('/x');
      expect(res.statusCode, 200);
      final client = DevtoolsHttpClient(MockClient((_) async => http.Response('real', 200)));
      expect((await client.get(base.resolve('/x'))).body, 'real');
      expect(sw.elapsedMilliseconds, lessThan(2000));
      expect(a.calls, 1);
      expect(Devtools.network.length, 0);
      dio.close();
    });

    test('turning the kit off at runtime switches simulation off', () {
      simOn(const SimRules(offline: true));
      Devtools.resolveEnabled(enabled: false);
      expect(sim().enabled, isFalse);
      expect(sim().active.value, isFalse);
      expect(sim().rules.anyActive, isFalse);
    });
  });
}
