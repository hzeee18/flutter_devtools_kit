import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

const _mainKey = ValueKey<String>('devtools_radial_main');

List<Widget> _rows({int count = 40}) => <Widget>[
  for (var i = 0; i < count; i++)
    SizedBox(
      height: 60,
      child: TextButton(onPressed: () {}, child: Text('row $i')),
    ),
  Semantics(
    identifier: 'deep_sem',
    child: SizedBox(
      height: 60,
      child: FilledButton(onPressed: () {}, child: const Text('With Semantics id')),
    ),
  ),
  SizedBox(
    height: 60,
    child: FilledButton(
      key: const ValueKey<String>('deep_key'),
      onPressed: () {},
      child: const Text('With ValueKey id'),
    ),
  ),
];

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.lazy});
  final bool lazy;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: lazy
        ? ListView(children: _rows())
        : SingleChildScrollView(child: Column(children: _rows())),
  );
}

Widget _kitApp({required bool lazy, List<NavigatorObserver> observers = const []}) =>
    FlutterDevtoolsKit(
      config: const DevtoolsConfig(),
      child: MaterialApp(
        navigatorObservers: observers,
        home: HomePage(lazy: lazy),
      ),
    );

Future<void> _openInventory(WidgetTester tester) async {
  await tester.tap(find.byKey(_mainKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.longPress(find.byKey(const ValueKey<String>('devtools_radial_item_xray')));
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _closeInventory(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('devtools_panel_close')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Finder _badges() => find.byWidgetPredicate((w) {
  final k = w.key;
  return k is ValueKey<String> && k.value.startsWith('devtools_xray_badge_');
});

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('screen segment', () {
    testWidgets('overscroll/stretch framework widgets never become the screen', (tester) async {
      // Material's scroll behavior wraps scrollables in StretchingOverscrollIndicator
      // -> StretchEffect (a public StatelessWidget).
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                TextButton(onPressed: () {}, child: const Text('One')),
                ElevatedButton(onPressed: () {}, child: const Text('Two')),
              ],
            ),
          ),
        ),
      );
      expect(find.byType(StretchEffect), findsWidgets, reason: 'the stretch wrapper is present');
      final r = const XrayScanner().scan(
        tester.element(find.byType(Scaffold)),
        viewport: const Size(800, 600),
      );
      expect(r.nodes, isNotEmpty);
      for (final n in r.nodes) {
        expect(n.screenName, 'screen', reason: n.suggestedId);
        expect(n.suggestedId, isNot(contains('stretch')));
      }
    });

    testWidgets('a framework wrapper inside a real page does not win over it', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HomePage(lazy: true)));
      final r = const XrayScanner().scan(
        tester.element(find.byType(MaterialApp)),
        viewport: const Size(800, 600),
      );
      expect(r.nodes, isNotEmpty);
      expect(r.nodes.map((n) => n.screenName).toSet(), <String>{'home_page'});
    });

    testWidgets('widget that directly builds a Scaffold is the screen', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: _Cart()));
      final r = const XrayScanner().scan(
        tester.element(find.byType(MaterialApp)),
        viewport: const Size(800, 600),
      );
      expect(r.nodes.single.screenName, 'cart');
    });

    testWidgets('route name wins over any widget name', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HomePage(lazy: true)));
      final root = tester.element(find.byType(MaterialApp));
      String screenFor(String? route) => const XrayScanner()
          .scan(root, viewport: const Size(800, 600), routeName: route)
          .nodes
          .first
          .screenName;
      expect(screenFor('/shop/phones/item/42'), 'shop_phones_item');
      expect(screenFor('/'), 'home');
      expect(screenFor('/settings?tab=a'), 'settings');
      expect(screenFor(null), 'home_page');
      expect(screenFor(''), 'home_page');
    });

    testWidgets('observer installed: inventory uses the current route', (tester) async {
      await tester.pumpWidget(
        FlutterDevtoolsKit(
          config: const DevtoolsConfig(),
          child: MaterialApp(
            navigatorObservers: [DevtoolsNavigatorObserver()],
            home: const HomePage(lazy: true),
            onGenerateRoute: (s) => MaterialPageRoute<void>(
              settings: s,
              builder: (_) => const Scaffold(body: Center(child: _PushedButton())),
            ),
          ),
        ),
      );
      await tester.pump();
      Devtools.xray.rescan();
      expect(Devtools.xray.result.nodes, isNotEmpty);
      expect(Devtools.xray.result.nodes.map((n) => n.screenName).toSet(), <String>{'home'});

      Navigator.of(tester.element(find.byType(HomePage))).pushNamed('/shop/phones/item/42?c=red');
      await tester.pumpAndSettle();
      Devtools.xray.rescan();
      final nodes = Devtools.xray.result.nodes;
      expect(nodes, isNotEmpty);
      expect(nodes.map((n) => n.screenName).toSet(), <String>{'shop_phones_item'});
      expect(nodes.single.suggestedId, 'shop_phones_item_elevated_button_buy');
    });

    testWidgets('no observer: falls back to the widget derived screen', (tester) async {
      await tester.pumpWidget(_kitApp(lazy: true));
      await tester.pump();
      Devtools.xray.rescan();
      expect(Devtools.xray.result.nodes.map((n) => n.screenName).toSet(), <String>{'home_page'});
    });
  });

  group('inventory vs badge layer', () {
    for (final lazy in <bool>[false, true]) {
      testWidgets('identified widgets below the fold (${lazy ? 'lazy ListView' : 'scroll view'})', (
        tester,
      ) async {
        await tester.pumpWidget(_kitApp(lazy: lazy));
        await tester.pump();

        // Inventory opened at the top of the page.
        await _openInventory(tester);
        final top = Devtools.xray.result;
        expect(top.total, greaterThan(0));
        expect(top.total, top.nodes.length);
        expect(top.hasIdCount + top.missingCount, top.total);
        expect(top.onScreenNodes.where((n) => n.hasId), isEmpty);
        if (lazy) {
          // Rows that were never built cannot be listed at all.
          expect(top.hasIdCount, 0);
        } else {
          // Everything is built: the identified widgets are counted although they
          // are below the fold, flagged as off screen.
          expect(top.hasIdCount, 2);
          expect(top.offScreenCount, greaterThan(0));
          expect(top.onScreenNodes.length, lessThan(top.total));
        }
        await _closeInventory(tester);

        // Scroll the identified widgets into view and turn the badges on.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -5000));
        await tester.pumpAndSettle();
        Devtools.xray.setShowBadges(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('SEM deep_sem'), findsOneWidget);
        expect(find.text('KEY deep_key'), findsOneWidget);

        // The inventory agrees with the badge layer.
        final r = Devtools.xray.result;
        expect(r.hasIdCount, 2, reason: 'badge layer found 2 ids, inventory must too');
        final badged = r.onScreenNodes;
        expect(_badges().evaluate().length, badged.length);
        expect(badged.where((n) => n.hasId).map((n) => n.primaryId).toSet(), <String>{
          'deep_sem',
          'deep_key',
        });
        for (final n in r.nodes.where((n) => n.hasId)) {
          expect(n.onScreen, isTrue);
        }
        expect(Devtools.xray.visibleNodes.length, r.total);
        Devtools.xray.setFilter(XrayFilter.hasId);
        expect(Devtools.xray.visibleNodes.map((n) => n.primaryId).toSet(), <String>{
          'deep_sem',
          'deep_key',
        });

        // The inventory screen lists the same widgets.
        Devtools.xray.setShowBadges(false);
        Devtools.xray.setFilter(XrayFilter.all);
        await _openInventory(tester);
        await tester.tap(find.text('Has ID').last);
        await tester.pump();
        expect(find.text('deep_sem'), findsOneWidget);
        expect(find.text('deep_key'), findsOneWidget);
      });
    }
  });
}

class _Cart extends StatelessWidget {
  const _Cart();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: TextButton(onPressed: () {}, child: const Text('Pay')),
  );
}

class _PushedButton extends StatelessWidget {
  const _PushedButton();
  @override
  Widget build(BuildContext context) => ElevatedButton(onPressed: () {}, child: const Text('Buy'));
}
