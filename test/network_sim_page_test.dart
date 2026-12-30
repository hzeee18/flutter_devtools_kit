import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_devtools_kit/src/network/sim/sim_input.dart';
import 'package:flutter_devtools_kit/src/network/sim/ui/network_sim_tab.dart';
import 'package:flutter_devtools_kit/src/network/sim/ui/sim_rule_editor.dart';
import 'package:flutter_devtools_kit/src/network/ui/network_detail_page.dart';
import 'package:flutter_devtools_kit/src/network/ui/network_tab.dart';
import 'package:flutter_test/flutter_test.dart';

class _OkAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString('{}', 200);

  @override
  void close({bool force = false}) {}
}

Widget _host(Widget child, {Locale? locale}) => MaterialApp(
  home: DevtoolsThemeScope(
    theme: DevtoolsTheme.dark,
    child: DevtoolsStringsScope(
      strings: DevtoolsStrings.forLocale(locale),
      child: Scaffold(body: child),
    ),
  ),
);

String _summary(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey<String>('devtools_sim_summary'))).data!;

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('SimInput', () {
    test('json: blank and valid pass, invalid gives a one-line message', () {
      expect(SimInput.jsonError(''), isNull);
      expect(SimInput.jsonError('{"a":[1,2]}'), isNull);
      final err = SimInput.jsonError('{"a": ');
      expect(err, isNotNull);
      expect(err!.contains('\n'), isFalse);
    });

    test('headers parse Name: value lines and flag the first bad one', () {
      final ok = SimInput.parseHeaders('X-A: 1\n\nContent-Type: text/plain; charset=utf-8');
      expect(ok.badLine, isNull);
      expect(ok.headers, {'X-A': '1', 'Content-Type': 'text/plain; charset=utf-8'});
      expect(SimInput.parseHeaders('X-A: 1\nnonsense').badLine, 'nonsense');
    });

    test('status must be 100..599', () {
      expect(SimInput.parseStatus('404'), 404);
      expect(SimInput.parseStatus('99'), isNull);
      expect(SimInput.parseStatus('600'), isNull);
      expect(SimInput.parseStatus('abc'), isNull);
    });
  });

  group('page', () {
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('everything below the master switch is inert while off', (tester) async {
      tall(tester);
      final s = NetworkSimStore();
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      expect(find.byKey(const ValueKey<String>('devtools_sim_banner')), findsNothing);
      expect(_summary(tester), 'Simulation is off. Requests are untouched.');
      await tester.tap(
        find.byKey(const ValueKey<String>('devtools_sim_effect_fail')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(s.rules.offline, isFalse);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_master')));
      await tester.pump();
      expect(s.enabled, isTrue);
      expect(s.active.value, isTrue);
      expect(find.byKey(const ValueKey<String>('devtools_sim_banner')), findsOneWidget);
      expect(_summary(tester), 'On, but no rule is enabled.');
      // "Fail the connection" defaults to no connectivity.
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_effect_fail')));
      await tester.pump();
      expect(s.rules.offline, isTrue);
      expect(s.rules.effect, SimEffect.fail);
      expect(_summary(tester), 'Offline');
    });

    testWidgets('presets, status chips and the summary line', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_preset_2g')));
      await tester.pump();
      expect(s.rules.delay.enabled, isTrue);
      expect(s.rules.delay.delay, SimDelayRule.twoG.delay);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_effect_respond')));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey<String>('devtools_sim_mock_status')), '429');
      await tester.pump();
      expect(s.rules.mock.statusCode, 429);
      expect(_summary(tester), 'Delay 3500 ms ± 1000  ·  Mock 429');

      // One effect at a time: choosing a failure disarms the response.
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_effect_fail')));
      await tester.pump();
      expect(s.rules.mock.enabled, isFalse);
      expect(s.rules.effect, SimEffect.fail);

      // A latency that would be thrown away says so.
      expect(find.byKey(const ValueKey<String>('devtools_sim_delay_ignored')), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('devtools_sim_failure_connectionRefused')),
      );
      await tester.pump();
      expect(s.rules.error.kind, SimErrorKind.connectionRefused);
      expect(find.byKey(const ValueKey<String>('devtools_sim_delay_ignored')), findsNothing);
    });

    testWidgets('rules changed by app code reach the fields that show them', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey<String>('devtools_sim_delay_ms')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        '500',
      );

      // Something other than this page sets the rules.
      s.configure(
        enabled: true,
        rules: const SimRules(
          delay: SimDelayRule(enabled: true, delay: Duration(seconds: 2)),
          mock: SimMockRule(enabled: true, statusCode: 418, body: '{"a":1}'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey<String>('devtools_sim_delay_ms')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        '2000',
        reason: 'a field showing 500 while 2000 is in force is a lie',
      );
      expect(
        tester
            .widget<TextField>(
              find.descendant(
                of: find.byKey(const ValueKey<String>('devtools_sim_mock_status')),
                matching: find.byType(TextField),
              ),
            )
            .controller!
            .text,
        '418',
      );
    });

    testWidgets('typing is not fought by the rebuild it causes', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.pump();
      final field = find.byKey(const ValueKey<String>('devtools_sim_delay_ms'));
      await tester.enterText(field, '750');
      await tester.pump();
      final inner = find.descendant(of: field, matching: find.byType(TextField));
      expect(tester.widget<TextField>(inner).controller!.text, '750');
      expect(s.rules.delay.delay, const Duration(milliseconds: 750));
    });

    testWidgets('custom delay field updates the rule', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.enterText(find.byKey(const ValueKey<String>('devtools_sim_delay_ms')), '750');
      await tester.enterText(find.byKey(const ValueKey<String>('devtools_sim_jitter_ms')), '100');
      await tester.pump();
      expect(s.rules.delay.delay, const Duration(milliseconds: 750));
      expect(s.rules.delay.jitter, const Duration(milliseconds: 100));
    });

    testWidgets('mock JSON is validated; invalid text is not applied', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      // The response editor only exists once that effect is chosen.
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_effect_respond')));
      await tester.pump();
      final body = find.byKey(const ValueKey<String>('devtools_sim_mock_body'));
      await tester.enterText(body, '{"a": 1}');
      await tester.pump();
      expect(s.rules.mock.body, '{"a": 1}');
      expect(find.byKey(const ValueKey<String>('devtools_sim_json_ok')), findsOneWidget);

      await tester.enterText(body, '{"a": ');
      await tester.pump();
      expect(s.rules.mock.body, '{"a": 1}'); // last valid text stays
      expect(find.textContaining('Invalid JSON'), findsOneWidget);
      expect(find.textContaining('Not applied'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('devtools_sim_json_ok')), findsNothing);
    });

    testWidgets('Indonesian strings', (tester) async {
      tall(tester);
      await tester.pumpWidget(
        _host(NetworkSimTab(store: NetworkSimStore()), locale: const Locale('id')),
      );
      expect(find.text('Simulasi jaringan'), findsOneWidget);
    });

    testWidgets('network row and detail mark simulated requests', (tester) async {
      tall(tester);
      Devtools.init();
      Devtools.networkSim
        ..update(const SimRules(error: SimErrorRule(enabled: true, statusCode: 500)))
        ..setEnabled(true);
      final dio = Dio()
        ..httpClientAdapter = _OkAdapter()
        ..interceptors.add(DevtoolsDioInterceptor());
      await tester.runAsync(() async {
        try {
          await dio.get<dynamic>('https://api.test/users');
        } on DioException catch (_) {}
      });
      final entry = Devtools.network.entries.single;

      await tester.pumpWidget(_host(NetworkTab(store: Devtools.network)));
      expect(find.text('SIM mocked 500'), findsOneWidget);

      await tester.pumpWidget(_host(NetworkDetailPage(entry: entry, store: Devtools.network)));
      expect(find.byKey(const ValueKey<String>('devtools_network_sim_note')), findsOneWidget);
      expect(find.text('SIM mocked 500'), findsOneWidget);
      dio.close();
    });
  });

  group('endpoint rule editor', () {
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('returns a rule built from what was typed', (tester) async {
      tall(tester);
      SimEndpointRule? saved;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await showSimRuleEditor(
                  context,
                  suggestedPattern: 'a.co/api/users/42',
                  suggestedMethod: 'GET',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // The suggestion arrives already filled in.
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey<String>('devtools_sim_rule_pattern')))
            .controller!
            .text,
        'a.co/api/users/42',
      );

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_effect_respond')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_save')));
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.matcher.pattern, 'a.co/api/users/42');
      expect(saved!.matcher.method, 'GET');
      expect(saved!.rules.effect, SimEffect.respond);
      expect(saved!.enabled, isTrue);
    });

    testWidgets('the method is picked from the dropdown, and lands on the rule', (tester) async {
      tall(tester);
      SimEndpointRule? saved;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await showSimRuleEditor(context, suggestedPattern: '/users');
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_method')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('GET').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_save')));
      await tester.pumpAndSettle();

      expect(saved!.matcher.method, 'GET');
      expect(saved!.matcher.matches(Uri.parse('https://a.co/users'), 'GET'), isTrue);
      expect(
        saved!.matcher.matches(Uri.parse('https://a.co/users'), 'POST'),
        isFalse,
        reason: 'POST /users must be left alone',
      );
    });

    testWidgets('a rule starts on any method', (tester) async {
      tall(tester);
      SimEndpointRule? saved;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await showSimRuleEditor(context, suggestedPattern: '/users');
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_save')));
      await tester.pumpAndSettle();
      expect(saved!.matcher.method, SimMatcher.anyMethod);
    });

    testWidgets('a method outside the list, like HEAD, still opens the editor', (tester) async {
      tall(tester);
      SimEndpointRule? saved;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await showSimRuleEditor(
                  context,
                  suggestedPattern: '/thumb.png',
                  suggestedMethod: 'HEAD',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byKey(const ValueKey<String>('devtools_sim_rule_method')),
            )
            .value,
        'HEAD',
      );
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_save')));
      await tester.pumpAndSettle();
      expect(saved!.matcher.method, 'HEAD');
    });

    testWidgets('a blank pattern cannot be saved', (tester) async {
      tall(tester);
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) =>
                TextButton(onPressed: () => showSimRuleEditor(context), child: const Text('open')),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey<String>('devtools_sim_rule_save')))
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('devtools_sim_rule_pattern')),
        '   ',
      );
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey<String>('devtools_sim_rule_save')))
            .onPressed,
        isNull,
        reason: 'whitespace is not a pattern',
      );
    });

    testWidgets('cancel returns nothing', (tester) async {
      tall(tester);
      var called = false;
      SimEndpointRule? saved;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await showSimRuleEditor(context, suggestedPattern: '*/x');
                called = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_cancel')));
      await tester.pumpAndSettle();
      expect(called, isTrue);
      expect(saved, isNull);
    });
  });

  group('endpoint rules on the Simulation page', () {
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('a rule can be added, toggled off, reordered and deleted', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_add_rule')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('devtools_sim_rule_pattern')),
        '*/users',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_save')));
      await tester.pumpAndSettle();
      expect(s.endpointRules.single.matcher.pattern, '*/users');
      expect(find.textContaining('*/users'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_switch_0')));
      await tester.pump();
      expect(s.endpointRules.single.enabled, isFalse);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_delete_0')));
      await tester.pump();
      expect(s.endpointRules, isEmpty);
    });

    testWidgets('moving a rule up changes which one wins', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/a'),
          rules: SimRules(mock: SimMockRule(enabled: true, statusCode: 201)),
        ),
      );
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/a'),
          rules: SimRules(mock: SimMockRule(enabled: true, statusCode: 500)),
        ),
      );
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_up_1')));
      await tester.pump();
      expect(s.endpointRules.first.rules.mock.statusCode, 500);
    });

    testWidgets('the global section says it only covers what no rule claimed', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '*/users')));
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      expect(find.text(const DevtoolsStringsEn().simGlobalHint), findsOneWidget);
    });

    testWidgets('with no rules the page says the settings cover everything', (tester) async {
      tall(tester);
      await tester.pumpWidget(_host(NetworkSimTab(store: NetworkSimStore()..setEnabled(true))));
      expect(find.text(const DevtoolsStringsEn().simRulesEmpty), findsOneWidget);
    });
  });

  group('simulate an endpoint from a request', () {
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('adding a rule says so, and says when simulation is off', (tester) async {
      tall(tester);
      Devtools.init();
      final dio = Dio()
        ..httpClientAdapter = _OkAdapter()
        ..interceptors.add(DevtoolsDioInterceptor());
      await tester.runAsync(() async {
        try {
          await dio.get<dynamic>('https://api.test/users/1');
        } on DioException catch (_) {}
      });
      final entry = Devtools.network.entries.single;
      await tester.pumpWidget(_host(NetworkDetailPage(entry: entry, store: Devtools.network)));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_network_simulate')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_save')));
      await tester.pumpAndSettle();

      expect(Devtools.network.sim.endpointRules, hasLength(1));
      // Simulation is off by default, so saving a rule changes nothing yet:
      // silently doing nothing is the wrong answer here.
      expect(Devtools.network.sim.enabled, isFalse);
      expect(find.text(const DevtoolsStringsEn().simRuleAddedOff), findsOneWidget);
      dio.close();
    });

    testWidgets('the detail page opens the editor filled in from the request', (tester) async {
      tall(tester);
      Devtools.init();
      final dio = Dio()
        ..httpClientAdapter = _OkAdapter()
        ..interceptors.add(DevtoolsDioInterceptor());
      await tester.runAsync(() async {
        try {
          await dio.get<dynamic>('https://api.test/api/users/42?x=1');
        } on DioException catch (_) {}
      });
      final entry = Devtools.network.entries.single;

      await tester.pumpWidget(_host(NetworkDetailPage(entry: entry, store: Devtools.network)));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_network_simulate')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey<String>('devtools_sim_rule_pattern')))
            .controller!
            .text,
        'api.test/api/users/42',
        reason: 'the query string is not part of a pattern',
      );
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byKey(const ValueKey<String>('devtools_sim_rule_method')),
            )
            .value,
        'GET',
        reason: 'the request method arrives already picked',
      );

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_rule_save')));
      await tester.pumpAndSettle();
      expect(Devtools.network.sim.endpointRules.single.matcher.pattern, 'api.test/api/users/42');
      dio.close();
    });
  });

  group('the page counts endpoint rules as rules', () {
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Future<void> pumpWith(WidgetTester tester, NetworkSimStore s) async {
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.pump();
    }

    testWidgets('an armed endpoint rule is not "no rule is enabled"', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true, statusCode: 302)),
        ),
      );
      await pumpWith(tester, s);
      expect(_summary(tester), isNot(const DevtoolsStringsEn().simSummaryNone));
      expect(
        find.text(const DevtoolsStringsEn().simActiveBanner),
        findsOneWidget,
        reason: 'requests really are being altered',
      );
    });

    testWidgets('a disabled rule does not count', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(
        const SimEndpointRule(
          matcher: SimMatcher(pattern: '*/users'),
          rules: SimRules(mock: SimMockRule(enabled: true)),
          enabled: false,
        ),
      );
      await pumpWith(tester, s);
      expect(find.text(const DevtoolsStringsEn().simIdleBanner), findsOneWidget);
    });

    testWidgets('a rule that simulates nothing does not count either', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      s.addEndpointRule(const SimEndpointRule(matcher: SimMatcher(pattern: '*/users')));
      await pumpWith(tester, s);
      expect(find.text(const DevtoolsStringsEn().simIdleBanner), findsOneWidget);
    });
  });

  group('packet loss on the page', () {
    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('switching loss on and setting a share reaches the rules', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey<String>('devtools_sim_loss_switch')));
      await tester.pump();
      expect(s.rules.loss.enabled, isTrue);

      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey<String>('devtools_sim_loss_percent')),
          matching: find.byType(TextField),
        ),
        '35',
      );
      await tester.pump();
      expect(s.rules.loss.percent, 35);
    });

    testWidgets('the page reports what was actually dropped', (tester) async {
      tall(tester);
      final s = NetworkSimStore(random: Random(1))..setEnabled(true);
      s.update(const SimRules(loss: SimLossRule(enabled: true, percent: 100)));
      for (var i = 0; i < 4; i++) {
        s.lossDraw(Uri.parse('https://a.co/$i'), 'GET');
      }
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.pump();
      expect(
        find.text(const DevtoolsStringsEn().simLossTally(4, 4)),
        findsOneWidget,
        reason: 'a random effect has to say what it really did',
      );
    });

    testWidgets('no tally before anything has been drawn', (tester) async {
      tall(tester);
      final s = NetworkSimStore()..setEnabled(true);
      s.update(const SimRules(loss: SimLossRule(enabled: true, percent: 50)));
      await tester.pumpWidget(_host(NetworkSimTab(store: s)));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('devtools_sim_loss_tally')), findsNothing);
    });
  });
}
