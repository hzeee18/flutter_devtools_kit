// ignore_for_file: invalid_use_of_protected_member
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_devtools_kit/src/core/ring_buffer.dart';
import 'package:flutter_devtools_kit/src/network/body_collector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Spy {
  int calls = 0;
  Map<String, Object?> toJson() {
    calls++;
    return {'spied': true};
  }
}

class _RebuildCounter extends StatelessWidget {
  const _RebuildCounter(this.counter);
  final List<int> counter;
  @override
  Widget build(BuildContext context) {
    counter[0]++;
    return const Scaffold(body: Text('host app'));
  }
}

Route<void> _route(String name, {Object? arguments}) => MaterialPageRoute<void>(
  settings: RouteSettings(name: name, arguments: arguments),
  builder: (_) => const SizedBox(),
);

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('release / disabled: the kit does nothing', () {
    test('Devtools.init is a no-op in release (nothing installed, nothing created)', () {
      Devtools.debugReleaseModeOverride = true;
      Devtools.init(const DevtoolsConfig(logs: LogsConfig(captureConsole: true)));
      expect(Devtools.enabled, isFalse);
      expect(Devtools.isInitialized, isFalse);
      expect(DevtoolsHttpOverrides.isInstalled, isFalse);
      expect(Devtools.consoleCapture.value, isFalse);
    });

    test('Devtools.log and the bloc / riverpod helpers buffer nothing', () {
      Devtools.debugReleaseModeOverride = true;
      Devtools.init();
      Devtools.log('hello', level: LogLevel.error);
      Devtools.logBlocEvent(Object(), 'e');
      Devtools.logBlocError(Object(), 'boom');
      Devtools.logRiverpodUpdate('p', 1, 2);
      Devtools.setConsoleCapture(true);
      expect(Devtools.logger.length, 0);
      expect(Devtools.logger.hasErrors.value, isFalse);
      expect(Devtools.consoleCapture.value, isFalse);
      expect(Devtools.buildReport(), '');
    });

    test('network: begin returns null, interceptor and http client pass through', () async {
      Devtools.debugReleaseModeOverride = true;
      Devtools.init();
      expect(
        Devtools.network.begin(
          source: NetworkSource.io,
          method: 'GET',
          uri: Uri.parse('https://x.test/'),
        ),
        isNull,
      );

      final options = RequestOptions(path: 'https://x.test/a', method: 'POST', data: {'a': 1});
      final handler = RequestInterceptorHandler();
      DevtoolsDioInterceptor().onRequest(options, handler);
      expect(options.extra, isEmpty);
      expect(options.headers.keys.where((k) => k.startsWith('x-devtools')), isEmpty);

      final client = DevtoolsHttpClient(MockClient((_) async => http.Response('{"ok":1}', 200)));
      final res = await client.get(Uri.parse('https://x.test/b'));
      expect(res.body, '{"ok":1}');
      expect(Devtools.network.length, 0);
    });

    test('router observer records nothing', () {
      Devtools.debugReleaseModeOverride = true;
      Devtools.init();
      final o = DevtoolsNavigatorObserver();
      o.didPush(_route('/'), null);
      o.didPush(_route('/a'), null);
      expect(Devtools.router.observerInstalled, isFalse);
      expect(Devtools.router.history, isEmpty);
      expect(Devtools.router.stack, isEmpty);
    });

    test('no log file is written, no directory created', () async {
      final dir = Directory.systemTemp.createTempSync('devtools_release_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final sub = Directory('${dir.path}/logs');
      Devtools.debugReleaseModeOverride = true;
      Devtools.init(DevtoolsConfig(logs: LogsConfig(enableFileLog: true, logDirectory: sub)));
      Devtools.log('x', level: LogLevel.error);
      await Devtools.logger.flushFiles();
      expect(sub.existsSync(), isFalse);
      expect(Devtools.logger.fileLogActive, isFalse);
    });

    test('allowInRelease (config) turns it on; enabled:false turns it off', () {
      Devtools.debugReleaseModeOverride = true;
      expect(Devtools.activate(enabled: true, allowInRelease: false), isFalse);
      expect(Devtools.activate(enabled: true, allowInRelease: true), isTrue);
      expect(Devtools.enabled, isTrue);
      Devtools.log('now recorded');
      expect(Devtools.logger.length, 1);
      expect(Devtools.activate(enabled: false, allowInRelease: true), isFalse);
      expect(Devtools.enabled, isFalse);
      expect(DevtoolsHttpOverrides.isInstalled, isFalse);

      Devtools.reset();
      Devtools.debugReleaseModeOverride = true;
      Devtools.init(const DevtoolsConfig(allowInRelease: true));
      expect(Devtools.enabled, isTrue);
    });

    testWidgets('the wrapper returns the identical child and does no work', (tester) async {
      const child = SizedBox(key: ValueKey<String>('same_child'));
      await tester.pumpWidget(
        const FlutterDevtoolsKit(debugReleaseModeOverride: true, child: child),
      );
      final element = tester.element(find.byType(FlutterDevtoolsKit));
      final children = <Widget>[];
      element.visitChildren((c) => children.add(c.widget));
      expect(children.single, same(child));
      expect(Devtools.enabled, isFalse);
      expect(Devtools.isInitialized, isFalse);
      expect(DevtoolsHttpOverrides.isInstalled, isFalse);
      expect(Devtools.xray.isAttached, isFalse);
      expect(find.byKey(const ValueKey<String>('devtools_radial_main')), findsNothing);
    });

    // Reported from a QA build: `allowInRelease: true` had no effect, because
    // the wrapper's own `enabled` default was `!kReleaseMode` and `isActive`
    // returns early on it. The default must carry no release-mode decision.
    test('the master switch has no release-mode-dependent default', () {
      const kit = FlutterDevtoolsKit(child: SizedBox());
      expect(kit.enabled, isNull);
    });

    testWidgets('release + allowInRelease, master switch untouched: on', (tester) async {
      await tester.pumpWidget(
        const FlutterDevtoolsKit(
          debugReleaseModeOverride: true,
          allowInRelease: true,
          child: MaterialApp(home: SizedBox()),
        ),
      );
      expect(Devtools.enabled, isTrue);
    });

    testWidgets('release + config allowInRelease, master switch untouched: on', (tester) async {
      await tester.pumpWidget(
        const FlutterDevtoolsKit(
          debugReleaseModeOverride: true,
          config: DevtoolsConfig(allowInRelease: true),
          child: MaterialApp(home: SizedBox()),
        ),
      );
      expect(Devtools.enabled, isTrue);
    });

    testWidgets('release without allowInRelease stays off', (tester) async {
      await tester.pumpWidget(
        const FlutterDevtoolsKit(
          debugReleaseModeOverride: true,
          child: MaterialApp(home: SizedBox()),
        ),
      );
      expect(Devtools.enabled, isFalse);
    });

    testWidgets('enabled: false is just as cheap', (tester) async {
      const child = SizedBox();
      await tester.pumpWidget(const FlutterDevtoolsKit(enabled: false, child: child));
      expect(Devtools.enabled, isFalse);
      expect(Devtools.isInitialized, isFalse);
      Devtools.log('ignored');
      expect(Devtools.logger.length, 0);
    });
  });

  group('efficiency guards', () {
    testWidgets('recording entries never rebuilds the host app or the idle HUD', (tester) async {
      final builds = <int>[0];
      await tester.pumpWidget(
        FlutterDevtoolsKit(
          config: const DevtoolsConfig(),
          child: MaterialApp(
            navigatorObservers: [DevtoolsNavigatorObserver()],
            home: _RebuildCounter(builds),
          ),
        ),
      );
      await tester.pump();
      final before = builds[0];

      // With no tool page open nobody listens to the stores, only to the flags.
      expect(Devtools.logger.hasListeners, isFalse);
      expect(Devtools.network.hasListeners, isFalse);
      expect(Devtools.router.hasListeners, isFalse);

      for (var i = 0; i < 300; i++) {
        Devtools.log('line $i');
        final e = Devtools.network.begin(
          source: NetworkSource.io,
          method: 'GET',
          uri: Uri.parse('https://x.test/$i'),
        )!;
        Devtools.network.complete(e, statusCode: 200, body: '{}');
        Devtools.router.didPush('root', _route('/r$i'), null);
      }
      await tester.pump();
      expect(builds[0], before, reason: 'host rebuilt by capture');

      // The red dot flag flips once, not per entry.
      var flips = 0;
      void onFlip() => flips++;
      Devtools.logger.hasErrors.addListener(onFlip);
      for (var i = 0; i < 50; i++) {
        Devtools.logger.error('boom $i');
      }
      Devtools.logger.hasErrors.removeListener(onFlip);
      expect(flips, 1);
      await tester.pump();
      expect(builds[0], before);
    });

    test('formatting waits for a detail view (network bodies, route args)', () {
      final spyReq = _Spy();
      final spyRes = _Spy();
      final store = NetworkStore();
      final e = store.begin(
        source: NetworkSource.dio,
        method: 'POST',
        uri: Uri.parse('https://x.test/'),
        requestBodyRaw: spyReq,
      )!;
      store.complete(e, statusCode: 200, bodyRaw: spyRes, size: 10);
      expect(spyReq.calls, 0);
      expect(spyRes.calls, 0);
      expect(e.hasPendingRequestBody, isTrue);
      expect(e.hasPendingResponseBody, isTrue);
      expect(e.responseSize, 10); // known size: no formatting needed

      // First display formats, once.
      expect(e.responseBody, contains('spied'));
      expect(e.responseBody, contains('spied'));
      expect(e.responseBodyPretty, contains('"spied": true'));
      expect(e.responseBodyTyped, isNotNull);
      expect(spyRes.calls, 1, reason: 'memoized');

      final routes = RouterStore();
      final args = _Spy();
      routes.registerObserver('root');
      final d = _route('/d', arguments: args);
      routes.didPush('root', d, null);
      routes.didPush('root', _route('/e'), d);
      expect(args.calls, 0, reason: 'not formatted at push time');
      final entry = routes.history.first;
      expect(entry.argumentsText, contains('spied'));
      expect(entry.argumentsText, contains('spied'));
      expect(routes.stack.first.argumentsText, contains('spied'));
      expect(args.calls, 1, reason: 'one formatting shared by every copy');
    });

    test('buffers never grow past their capacity', () {
      final ring = RingBuffer<int>(5);
      for (var i = 0; i < 1000; i++) {
        ring.add(i);
      }
      expect(ring.length, 5);
      expect(ring.capacity, 5);
      expect(ring.view, [995, 996, 997, 998, 999]);

      final logger = DevtoolsLogger(config: const LogsConfig(maxEntries: 50));
      for (var i = 0; i < 1000; i++) {
        logger.add('m$i');
      }
      expect(logger.length, 50);
      expect(logger.view.first.message, 'm950');

      final net = NetworkStore(config: const NetworkConfig(maxEntries: 20));
      for (var i = 0; i < 100; i++) {
        net.begin(source: NetworkSource.io, method: 'GET', uri: Uri.parse('https://x.test/$i'));
      }
      expect(net.length, 20);
      expect(net.view.first.uri.path, '/80');

      final routes = RouterStore(config: const RouterInspectorConfig(maxHistory: 7));
      routes.registerObserver('root');
      Route<void>? prev;
      for (var i = 0; i < 100; i++) {
        final r = _route('/r$i');
        routes.didPush('root', r, prev);
        prev = r;
      }
      expect(routes.history, hasLength(7));
      expect(routes.stack, hasLength(100), reason: 'the live stack mirrors the Navigator');
    });

    test('ring buffer: order, view without copy, resize', () {
      final ring = RingBuffer<int>(4)..add(1);
      final view = ring.view;
      ring
        ..add(2)
        ..add(3);
      expect(view, [1, 2, 3], reason: 'live view');
      expect(ring.toList(), [1, 2, 3]);
      expect(() => view.add(9), throwsUnsupportedError);
      ring
        ..add(4)
        ..add(5);
      expect(ring.view, [2, 3, 4, 5]);
      ring.capacity = 2;
      expect(ring.view, [4, 5]);
      ring.capacity = 6;
      ring.add(6);
      expect(ring.view, [4, 5, 6]);
      expect(ring[0], 4);
      expect(() => ring[3], throwsRangeError);
      ring.removeWhere((e) => e.isEven);
      expect(ring.view, [5]);
    });

    test('network failure flag and counter stay exact', () {
      final store = NetworkStore(config: const NetworkConfig(maxEntries: 3));
      NetworkEntry open() =>
          store.begin(source: NetworkSource.io, method: 'GET', uri: Uri.parse('https://x.test/'))!;
      final a = open();
      expect(store.hasFailures.value, isFalse);
      store.complete(a, statusCode: 500);
      expect(store.failedCount, 1);
      expect(store.hasFailures.value, isTrue);
      store.complete(open(), statusCode: 200);
      store.fail(open(), 'timeout');
      expect(store.failedCount, 2);
      open(); // evicts the 500
      expect(store.failedCount, 1);
      store.clear();
      expect(store.failedCount, 0);
      expect(store.hasFailures.value, isFalse);
    });

    test('request / response bodies are capped and the real size is kept', () {
      final store = NetworkStore(config: const NetworkConfig(maxBodyBytes: 100));
      final text = 'x' * 1000;
      final e = store.begin(
        source: NetworkSource.dio,
        method: 'POST',
        uri: Uri.parse('https://x.test/'),
        requestBodyRaw: {'big': text},
      )!;
      store.complete(e, statusCode: 200, bodyRaw: text);
      expect(e.requestBody!.length, 100);
      expect(e.requestBodyTruncated, isTrue);
      expect(e.requestBodySize, greaterThan(1000), reason: 'real size, not the capped one');
      expect(e.responseBody!.length, 100);
      expect(e.responseBodyTruncated, isTrue);
      expect(e.responseSize, 1000);

      final c = BodyCollector(100)..add(List<int>.filled(1000, 65));
      expect(c.total, 1000);
      expect(c.truncated, isTrue);
      expect(c.decode('text/plain')!.length, 100);
      final e2 = store.begin(
        source: NetworkSource.io,
        method: 'GET',
        uri: Uri.parse('https://x.test/2'),
      )!;
      store.finish(
        e2,
        bodyRaw: c,
        contentType: 'text/plain',
        size: c.total,
        truncated: c.truncated,
      );
      expect(e2.responseBody!.length, 100);
      expect(e2.responseSize, 1000);
      expect(e2.responseBodyTruncated, isTrue);
    });

    test('theme value equality: an identical rebuilt theme does not invalidate the scope', () {
      expect(const DevtoolsTheme(), DevtoolsTheme.dark);
      expect(const DevtoolsTheme().hashCode, DevtoolsTheme.dark.hashCode);
      expect(DevtoolsTheme.dark == DevtoolsTheme.light(), isFalse);
      expect(const DevtoolsTheme(accent: Color(0xFFFFB454)) == DevtoolsTheme.dark, isFalse);
      const scope = DevtoolsThemeScope(theme: DevtoolsTheme(), child: SizedBox());
      expect(
        scope.updateShouldNotify(
          const DevtoolsThemeScope(theme: DevtoolsTheme(), child: SizedBox()),
        ),
        isFalse,
      );
    });
  });
}
