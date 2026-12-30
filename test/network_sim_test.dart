import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_devtools_kit/src/network/sim/ui/sim_pills.dart';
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
      // A forced status is folded into `mock` on the way in: one representation
      // for "a response we made up", so the page cannot edit one while the
      // other fires. The status and body are unchanged.
      expect(entry.simulation!.outcome, SimOutcome.mock);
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
    test('the loss draw runs once per request, not once per capture layer', () async {
      // Dio sits on top of dart:io, and both capture layers ask for a plan.
      // For the older effects that was harmless: the second answer matched the
      // first and was discarded. A random draw re-rolls, so the real loss rate
      // became 1-(1-p)^2 and the drop lost its record on the way.
      simOn(const SimRules(loss: SimLossRule(enabled: true, percent: 0)));
      final dio = Dio(BaseOptions(baseUrl: base.toString()))
        ..interceptors.add(DevtoolsDioInterceptor());
      await dio.get<dynamic>('/x');
      expect(sim().lossConsidered, 1, reason: 'one request is one draw');
      expect(hits, 1);
      dio.close();
    });

    test('a dropped request is drawn once and keeps its record', () async {
      simOn(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      final dio = Dio(BaseOptions(baseUrl: base.toString()))
        ..interceptors.add(DevtoolsDioInterceptor());
      await expectLater(dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
      expect(sim().lossConsidered, 1);
      expect(sim().lossDropped, 1);
      expect(hits, 0, reason: 'a dropped request never reaches the server');
      final e = Devtools.network.entries.single;
      expect(e.simulation, isNotNull, reason: 'without it the drop looks like a real failure');
      dio.close();
    });

    test('plain dart:io traffic is drawn too, exactly once', () async {
      simOn(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      final client = HttpClient();
      await expectLater(
        client.getUrl(base.resolve('/x')).then((r) => r.close()),
        throwsA(isA<Object>()),
      );
      expect(sim().lossConsidered, 1);
      expect(sim().lossDropped, 1);
      expect(hits, 0);
      client.close(force: true);
    });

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
      expect(e.simulation!.outcome, SimOutcome.mock);
      expect(e.simulation!.statusCode, 500);
      expect(e.simulation!.delay, const Duration(milliseconds: 20));
      expect(Devtools.network.failedCount, 1);
      dio.close();
    });

    test('a dropped request is marked as simulated, like any other effect', () async {
      simOn(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      final dio = dioWith(_CountingAdapter());
      await expectLater(dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
      final e = Devtools.network.entries.single;
      expect(
        e.simulation,
        isNotNull,
        reason: 'without the record the row shows no SIM pill and the drop looks real',
      );
      expect(e.simulation!.outcome, SimOutcome.connectionTimeout);
      expect(e.isSimulated, isTrue);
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

  group('effect: the page offers what actually differs', () {
    test('a forced status is a response, not a transport failure', () {
      // The point the four switches hid: "force error 500" and "mock 500"
      // produce the same SimPlan. Only failing-vs-answering really differs.
      const forced = SimRules(
        error: SimErrorRule(enabled: true, kind: SimErrorKind.status, statusCode: 500),
      );
      expect(forced.effect, SimEffect.respond);
      expect(const SimRules(mock: SimMockRule(enabled: true)).effect, SimEffect.respond);
    });

    test('transport failures, offline included, are one effect', () {
      expect(const SimRules(offline: true).effect, SimEffect.fail);
      expect(const SimRules(offline: true).failure, SimFailure.offline);
      for (final (kind, failure) in <(SimErrorKind, SimFailure)>[
        (SimErrorKind.connectionTimeout, SimFailure.connectionTimeout),
        (SimErrorKind.receiveTimeout, SimFailure.receiveTimeout),
        (SimErrorKind.connectionRefused, SimFailure.connectionRefused),
        (SimErrorKind.noRoute, SimFailure.noRoute),
      ]) {
        final r = SimRules(error: SimErrorRule(enabled: true, kind: kind));
        expect(r.effect, SimEffect.fail, reason: '$kind should fail the connection');
        expect(r.failure, failure);
      }
    });

    test('nothing chosen means the request goes out untouched', () {
      expect(const SimRules().effect, SimEffect.passThrough);
      expect(const SimRules(delay: SimDelayRule(enabled: true)).effect, SimEffect.passThrough);
    });

    test('the reported effect matches what plan() would really do', () {
      // plan() resolves offline > error > mock. With all three set, offline is
      // what happens, so that is what the page must show.
      const all = SimRules(
        offline: true,
        error: SimErrorRule(enabled: true),
        mock: SimMockRule(enabled: true),
      );
      expect(all.effect, SimEffect.fail);
      expect(all.failure, SimFailure.offline);
    });

    test('choosing an effect leaves no other one armed', () {
      const start = SimRules(
        offline: true,
        error: SimErrorRule(enabled: true),
        mock: SimMockRule(enabled: true),
      );
      final responding = start.withEffect(SimEffect.respond);
      expect(responding.offline, isFalse);
      expect(responding.error.enabled, isFalse);
      expect(responding.mock.enabled, isTrue);
      expect(responding.effect, SimEffect.respond);

      final through = start.withEffect(SimEffect.passThrough);
      expect(through.offline, isFalse);
      expect(through.error.enabled, isFalse);
      expect(through.mock.enabled, isFalse);
    });

    test('picking a failure kind switches the response off, and back', () {
      const start = SimRules(mock: SimMockRule(enabled: true));
      final refused = start.withFailure(SimFailure.connectionRefused);
      expect(refused.mock.enabled, isFalse);
      expect(refused.offline, isFalse);
      expect(refused.error.enabled, isTrue);
      expect(refused.error.kind, SimErrorKind.connectionRefused);
      expect(refused.effect, SimEffect.fail);

      final gone = refused.withFailure(SimFailure.offline);
      expect(gone.offline, isTrue);
      expect(gone.error.enabled, isFalse);
      expect(gone.effect, SimEffect.fail);
    });

    test('what was typed into the effect not chosen is kept', () {
      const start = SimRules(
        error: SimErrorRule(enabled: true, kind: SimErrorKind.noRoute),
        mock: SimMockRule(statusCode: 201, body: '{"a":1}'),
      );
      final responding = start.withEffect(SimEffect.respond);
      expect(responding.mock.statusCode, 201);
      expect(responding.mock.body, '{"a":1}');
      expect(responding.error.kind, SimErrorKind.noRoute, reason: 'the kind survives a round trip');
      expect(responding.withEffect(SimEffect.fail).failure, SimFailure.noRoute);
    });

    test('delay stacks on every effect', () {
      const start = SimRules(delay: SimDelayRule(enabled: true));
      for (final e in SimEffect.values) {
        expect(start.withEffect(e).delay.enabled, isTrue, reason: 'delay survives $e');
      }
    });
  });

  group('provenance: which rule simulated a request', () {
    test('the record says which pattern matched', () {
      const plan = SimPlan(delay: Duration.zero, outcome: SimOutcome.mock, pattern: '*/users');
      expect(plan.record.pattern, '*/users');
    });

    test('a global rule leaves the pattern null', () {
      const plan = SimPlan(delay: Duration.zero, outcome: SimOutcome.mock);
      expect(plan.record.pattern, isNull);
    });

    test('the pills name the pattern so several rules stay tellable apart', () {
      const s = DevtoolsStringsEn();
      const sim = NetworkSimulation(outcome: SimOutcome.mock, statusCode: 200, pattern: '*/users');
      expect(SimPills.labels(s, sim).any((l) => l.contains('*/users')), isTrue);
      const global = NetworkSimulation(outcome: SimOutcome.mock, statusCode: 200);
      expect(SimPills.labels(s, global).any((l) => l.contains('matched')), isFalse);
    });
  });

  group('endpoint rules in the store', () {
    test('the first matching rule wins and the rest are not consulted', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true, statusCode: 201)),
        ),
      );
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true, statusCode: 500)),
        ),
      );
      expect(s.plan(Uri.parse('https://a.co/users'), 'GET')!.statusCode, 201);
    });

    test('a rule that simulates nothing still stops the search', () {
      // "let this one endpoint through while everything else fails"
      final s = NetworkSimStore()..setEnabled(true);
      s.update(const SimRules(offline: true));
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '*/health')));
      // The rule wins, so the global offline never applies to it. The plan is
      // still recorded, so the tester can see which rule let it through.
      final health = s.plan(Uri.parse('https://a.co/health'), 'GET')!;
      expect(health.outcome, SimOutcome.none);
      expect(health.skipsNetwork, isFalse);
      expect(s.plan(Uri.parse('https://a.co/other'), 'GET')!.outcome, SimOutcome.offline);
    });

    test('a disabled rule is skipped', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true)),
          enabled: false,
        ),
      );
      expect(s.plan(Uri.parse('https://a.co/users'), 'GET'), isNull);
    });

    test('no rule matching falls back to the global rules', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.update(const SimRules(offline: true));
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '*/users')));
      expect(s.plan(Uri.parse('https://a.co/orders'), 'GET')!.outcome, SimOutcome.offline);
    });

    test('the plan carries the pattern that matched, and null for the global rule', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.update(const SimRules(offline: true));
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true)),
        ),
      );
      expect(s.plan(Uri.parse('https://a.co/users'), 'GET')!.pattern, '*/users');
      expect(s.plan(Uri.parse('https://a.co/orders'), 'GET')!.pattern, isNull);
    });

    test('rules can be reordered, which changes which one wins', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true, statusCode: 201)),
        ),
      );
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true, statusCode: 500)),
        ),
      );
      s.moveEndpointRule(1, 0);
      expect(s.plan(Uri.parse('https://a.co/users'), 'GET')!.statusCode, 500);
    });

    test('a rule can be edited in place and removed', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '*/users')));
      s.updateEndpointRule(0, const SimEndpointRule(matcher: SimMatcher(pattern: '*/orders')));
      expect(s.endpointRules.single.matcher.pattern, '*/orders');
      s.removeEndpointRule(0);
      expect(s.endpointRules, isEmpty);
    });

    test('every change notifies listeners', () {
      final s = NetworkSimStore();
      var beats = 0;
      s.addListener(() => beats++);
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '*/a')));
      s.updateEndpointRule(0, const SimEndpointRule(matcher: SimMatcher(pattern: '*/b')));
      s.moveEndpointRule(0, 0);
      s.removeEndpointRule(0);
      expect(beats, 4);
    });

    test('reset clears the endpoint rules too', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '*/x')));
      s.reset();
      expect(s.endpointRules, isEmpty);
    });

    test('the master switch still rules: off means no rule fires', () {
      final s = NetworkSimStore();
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true)),
        ),
      );
      expect(s.plan(Uri.parse('https://a.co/users'), 'GET'), isNull);
    });
  });

  group('delay presets cover the network types a tester names', () {
    test('each preset is enabled and ordered slowest to fastest', () {
      final presets = <SimDelayRule>[
        SimDelayRule.twoG,
        SimDelayRule.edge,
        SimDelayRule.slow3g,
        SimDelayRule.threeG,
        SimDelayRule.fourG,
        SimDelayRule.wifi,
      ];
      for (final p in presets) {
        expect(p.enabled, isTrue, reason: 'picking a preset turns the delay on');
      }
      for (var i = 1; i < presets.length; i++) {
        expect(
          presets[i].delay,
          lessThan(presets[i - 1].delay),
          reason: 'presets[$i] should be faster than the one before it',
        );
      }
    });

    test('every preset jitters, so latency is not suspiciously uniform', () {
      for (final p in <SimDelayRule>[
        SimDelayRule.twoG,
        SimDelayRule.edge,
        SimDelayRule.slow3g,
        SimDelayRule.threeG,
        SimDelayRule.fourG,
        SimDelayRule.wifi,
      ]) {
        expect(p.jitter, greaterThan(Duration.zero));
        expect(p.jitter, lessThan(p.delay), reason: 'jitter must not swamp the delay');
      }
    });
  });

  group('rules arriving from outside are normalised to one armed effect', () {
    test('a 0.2.0 forced status becomes the response the page edits', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.configure(
        enabled: true,
        rules: const SimRules(
          error: SimErrorRule(
            enabled: true,
            kind: SimErrorKind.status,
            statusCode: 503,
            body: 'nope',
          ),
        ),
      );
      final r = s.rules;
      expect(r.effect, SimEffect.respond);
      expect(r.mock.enabled, isTrue, reason: 'the page edits mock, so that is what must hold it');
      expect(r.mock.statusCode, 503);
      expect(r.mock.body, 'nope');
      expect(r.error.enabled, isFalse);

      // Behaviour is unchanged: the app still gets its 503.
      final plan = s.plan(Uri.parse('https://a.co/x'), 'GET')!;
      expect(plan.statusCode, 503);
      expect(plan.body, 'nope');
    });

    test('editing the status afterwards changes what actually fires', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.configure(
        enabled: true,
        rules: const SimRules(
          error: SimErrorRule(enabled: true, kind: SimErrorKind.status, statusCode: 503),
        ),
      );
      s.update(s.rules.copyWith(mock: s.rules.mock.copyWith(statusCode: 404)));
      expect(s.plan(Uri.parse('https://a.co/x'), 'GET')!.statusCode, 404);
    });

    test('offline and mock cannot both stay armed through update()', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.update(const SimRules(offline: true, mock: SimMockRule(enabled: true)));
      expect(s.rules.offline, isTrue);
      expect(s.rules.mock.enabled, isFalse, reason: 'offline wins, so mock must not look armed');
      expect(s.rules.effect, SimEffect.fail);
    });

    test('configure normalises too', () {
      final s = NetworkSimStore();
      s.configure(
        enabled: true,
        rules: const SimRules(
          offline: true,
          error: SimErrorRule(enabled: true),
          mock: SimMockRule(enabled: true),
        ),
      );
      expect(s.rules.error.enabled, isFalse);
      expect(s.rules.mock.enabled, isFalse);
      expect(s.rules.effect, SimEffect.fail);
    });

    test('a transport failure is left exactly as it was', () {
      final s = NetworkSimStore()..setEnabled(true);
      const rules = SimRules(
        error: SimErrorRule(enabled: true, kind: SimErrorKind.noRoute),
        delay: SimDelayRule(enabled: true),
      );
      s.update(rules);
      expect(s.rules.error.kind, SimErrorKind.noRoute);
      expect(s.rules.error.enabled, isTrue);
      expect(s.rules.delay.enabled, isTrue);
    });
  });

  group('a rule that lets a request through still says it fired', () {
    test('the plan records the pattern even when nothing is simulated', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.update(const SimRules(offline: true));
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '/health')));
      final plan = s.plan(Uri.parse('https://a.co/health'), 'GET');
      expect(plan, isNotNull, reason: 'a matched rule must be visible, not silent');
      expect(plan!.pattern, '/health');
      expect(plan.outcome, SimOutcome.none);
      expect(plan.skipsNetwork, isFalse, reason: 'the request still goes out for real');
      expect(plan.delay, Duration.zero);
    });

    test('no rule matching and nothing global stays null', () {
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '/health')));
      expect(s.plan(Uri.parse('https://a.co/other'), 'GET'), isNull);
    });
  });

  group('packet loss: some requests are dropped, not all', () {
    // The draw has its own entry point: `plan` is a pure function of the rules
    // and may be asked twice for one request, which a draw must never be.
    test('plan() never draws, so asking it twice cannot re-roll', () {
      final s = NetworkSimStore(random: Random(1))..setEnabled(true);
      s.update(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      expect(s.plan(Uri.parse('https://a.co/x'), 'GET'), isNull);
      expect(s.lossConsidered, 0);
    });

    test('0% drops nothing, 100% drops everything', () {
      SimPlan? drawWith(int percent) {
        final s = NetworkSimStore(random: Random(1))..setEnabled(true);
        s.update(SimRules(loss: SimLossRule(enabled: true, percent: percent)));
        return s.lossDraw(Uri.parse('https://a.co/x'), 'GET');
      }

      expect(drawWith(0), isNull);
      expect(drawWith(100)!.outcome, SimOutcome.connectionTimeout);
    });

    test('a dropped request never reaches the network', () {
      final s = NetworkSimStore(random: Random(1))..setEnabled(true);
      s.update(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      final plan = s.lossDraw(Uri.parse('https://a.co/x'), 'GET')!;
      expect(plan.skipsNetwork, isTrue);
      expect(plan.isTransportFailure, isTrue);
    });

    test('roughly the share asked for is dropped, over many requests', () {
      final s = NetworkSimStore(random: Random(7))..setEnabled(true);
      s.update(const SimRules(loss: SimLossRule(enabled: true, percent: 30)));
      var dropped = 0;
      for (var i = 0; i < 1000; i++) {
        if (s.lossDraw(Uri.parse('https://a.co/$i'), 'GET') != null) dropped++;
      }
      expect(dropped, greaterThan(200), reason: '30% of 1000, with room for chance');
      expect(dropped, lessThan(400));
    });

    test('the store counts what it dropped, and of how many', () {
      final s = NetworkSimStore(random: Random(3))..setEnabled(true);
      s.update(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      for (var i = 0; i < 5; i++) {
        s.lossDraw(Uri.parse('https://a.co/$i'), 'GET');
      }
      expect(s.lossConsidered, 5);
      expect(s.lossDropped, 5);
      expect(s.lossRate, 1.0);
    });

    test('nothing is counted while loss is off', () {
      final s = NetworkSimStore(random: Random(3))..setEnabled(true);
      s.update(const SimRules(delay: SimDelayRule(enabled: true)));
      expect(s.lossDraw(Uri.parse('https://a.co/x'), 'GET'), isNull);
      expect(s.lossConsidered, 0);
      expect(s.lossRate, 0);
    });

    test('nothing is drawn while the master switch is off', () {
      final s = NetworkSimStore(random: Random(3));
      s.update(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      expect(s.lossDraw(Uri.parse('https://a.co/x'), 'GET'), isNull);
      expect(s.lossConsidered, 0);
    });

    test('reset clears the tally', () {
      final s = NetworkSimStore(random: Random(3))..setEnabled(true);
      s.update(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      s.lossDraw(Uri.parse('https://a.co/x'), 'GET');
      s.reset();
      expect(s.lossDropped, 0);
      expect(s.lossConsidered, 0);
    });

    test('a request that survives the draw still gets the chosen effect', () {
      final s = NetworkSimStore(random: Random(1))..setEnabled(true);
      s.update(
        const SimRules(
          loss: SimLossRule(enabled: true, percent: 0),
          mock: SimMockRule(enabled: true, statusCode: 201),
        ),
      );
      final uri = Uri.parse('https://a.co/x');
      expect(s.lossDraw(uri, 'GET'), isNull);
      expect(s.plan(uri, 'GET')!.statusCode, 201);
    });

    test('loss counts as something happening', () {
      expect(const SimRules(loss: SimLossRule(enabled: true, percent: 10)).anyActive, isTrue);
      expect(const SimRules(loss: SimLossRule(percent: 10)).anyActive, isFalse);
    });

    test('an endpoint rule can drop only its own endpoint', () {
      final s = NetworkSimStore(random: Random(1))..setEnabled(true);
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '/flaky'),
          rules: SimRules(loss: SimLossRule(enabled: true, percent: 100)),
        ),
      );
      expect(s.lossDraw(Uri.parse('https://a.co/flaky'), 'GET')!.skipsNetwork, isTrue);
      expect(s.lossDraw(Uri.parse('https://a.co/stable'), 'GET'), isNull);
      expect(s.lossConsidered, 1, reason: 'only the matching endpoint is in the running');
    });
  });
}
