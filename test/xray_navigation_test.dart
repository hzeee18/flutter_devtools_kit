import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

Finder badgeFinder() => find.byWidgetPredicate((w) {
  final k = w.key;
  return k is ValueKey<String> && k.value.startsWith('devtools_xray_badge_');
});

/// Rects (in the full-screen HUD space) of every painted badge.
List<Rect> badgeRects(WidgetTester tester) => [
  for (final e in badgeFinder().evaluate()) tester.getRect(find.byKey(e.widget.key!)),
];

Widget app({required bool observer, bool slide = true}) => FlutterDevtoolsKit(
  config: const DevtoolsConfig(),
  child: MaterialApp(
    navigatorObservers: observer ? [DevtoolsNavigatorObserver()] : const [],
    home: const _PageA(),
  ),
);

class _PageA extends StatelessWidget {
  const _PageA();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        const SizedBox(height: 60),
        ElevatedButton(
          key: const ValueKey<String>('go_b'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: '/b'),
              builder: (_) => const _PageB(),
            ),
          ),
          child: const Text('Go to B'),
        ),
        TextButton(onPressed: () {}, child: const Text('Only on A')),
      ],
    ),
  );
}

class _PageB extends StatelessWidget {
  const _PageB();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        const SizedBox(height: 200),
        Padding(
          padding: const EdgeInsets.only(left: 40),
          child: FilledButton(onPressed: () {}, child: const Text('B one')),
        ),
        const SizedBox(height: 30),
        FilledButton(
          key: const ValueKey<String>('b_back'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Back from B'),
        ),
      ],
    ),
  );
}

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  Future<void> badgesOn(WidgetTester tester) async {
    await tester.pump();
    Devtools.xray.toggleBadges();
    await tester.pump();
  }

  void expectOnScreen(WidgetTester tester, Iterable<Rect> rects) {
    final screen = Offset.zero & (tester.view.physicalSize / tester.view.devicePixelRatio);
    for (final r in rects) {
      expect(screen.inflate(0.5).contains(r.topLeft), isTrue, reason: '$r starts off screen');
      expect(r.left, greaterThanOrEqualTo(-0.5));
    }
  }

  testWidgets('push: badges follow the NEW route, never the previous one', (tester) async {
    await tester.pumpWidget(app(observer: true));
    await badgesOn(tester);
    final goRectA = tester.getRect(find.byKey(const ValueKey<String>('go_b')));
    expect(
      Devtools.xray.result.nodes.any((n) => n.bounds == goRectA),
      isTrue,
      reason: 'page A is scanned',
    );

    await tester.tap(find.byKey(const ValueKey<String>('go_b')));
    await tester.pump(); // route pushed, transition starts
    // Mid-transition: nothing is painted, the controller is waiting.
    await tester.pump(const Duration(milliseconds: 80));
    expect(Devtools.xray.isSettling, isTrue);
    expect(badgeRects(tester), isEmpty, reason: 'no badges while the page is moving');

    await tester.pumpAndSettle();
    expect(Devtools.xray.isSettling, isFalse);
    final rects = badgeRects(tester);
    expect(rects, isNotEmpty);
    expectOnScreen(tester, rects);

    // Every badge belongs to a widget of page B at its final position.
    final backRect = tester.getRect(find.byKey(const ValueKey<String>('b_back')));
    final oneRect = tester.getRect(find.widgetWithText(FilledButton, 'B one'));
    final nodeRects = Devtools.xray.result.nodes.map((n) => n.bounds).toList();
    expect(nodeRects, contains(backRect));
    expect(nodeRects, contains(oneRect));
    expect(nodeRects.contains(goRectA), isFalse, reason: 'page A is covered: no stale rect');
    expect(
      Devtools.xray.result.nodes.where((n) => n.widgetType.contains('TextButton')),
      isEmpty,
      reason: "page A's TextButton is not on screen any more",
    );
    // Badges sit at the top-left of their widget.
    for (final n in Devtools.xray.result.nodes) {
      final r = tester.getRect(find.byKey(ValueKey<String>('devtools_xray_badge_${n.uid}')));
      expect(r.topLeft, n.bounds.topLeft);
    }
  });

  testWidgets('pop: badges come back for the previous page', (tester) async {
    await tester.pumpWidget(app(observer: true));
    await badgesOn(tester);
    final goRectA = tester.getRect(find.byKey(const ValueKey<String>('go_b')));
    await tester.tap(find.byKey(const ValueKey<String>('go_b')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('b_back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(badgeRects(tester), isEmpty, reason: 'nothing painted mid-pop');
    await tester.pumpAndSettle();

    final nodeRects = Devtools.xray.result.nodes.map((n) => n.bounds).toList();
    expect(nodeRects, contains(goRectA));
    expect(nodeRects, contains(tester.getRect(find.widgetWithText(TextButton, 'Only on A'))));
    expect(
      Devtools.xray.result.nodes.where((n) => n.widgetType.contains('FilledButton')),
      isEmpty,
      reason: 'page B is gone',
    );
    expectOnScreen(tester, badgeRects(tester));
  });

  testWidgets('without the observer the periodic scan still never shows stale badges', (
    tester,
  ) async {
    await tester.pumpWidget(app(observer: false));
    await badgesOn(tester);
    final goRectA = tester.getRect(find.byKey(const ValueKey<String>('go_b')));
    await tester.tap(find.byKey(const ValueKey<String>('go_b')));
    await tester.pumpAndSettle();
    // Let the periodic timer notice the new page and settle.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
    final nodeRects = Devtools.xray.result.nodes.map((n) => n.bounds).toList();
    expect(nodeRects.contains(goRectA), isFalse);
    expect(nodeRects, contains(tester.getRect(find.byKey(const ValueKey<String>('b_back')))));
    expectOnScreen(tester, badgeRects(tester));
  });

  testWidgets('resize / rotation re-measures the badges', (tester) async {
    await tester.pumpWidget(
      FlutterDevtoolsKit(
        config: const DevtoolsConfig(),
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const ValueKey<String>('centered'),
                onPressed: () {},
                child: const Text('Centered'),
              ),
            ),
          ),
        ),
      ),
    );
    await badgesOn(tester);
    final before = tester.getRect(find.byKey(const ValueKey<String>('centered')));
    expect(Devtools.xray.result.nodes.map((n) => n.bounds), contains(before));
    tester.view.physicalSize = const Size(900, 1600);
    addTearDown(tester.view.reset);
    await tester.pump();
    await tester.pumpAndSettle();
    final after = tester.getRect(find.byKey(const ValueKey<String>('centered')));
    expect(after, isNot(before));
    final nodes = Devtools.xray.result.nodes.map((n) => n.bounds).toList();
    expect(nodes, contains(after));
    expect(nodes.contains(before), isFalse, reason: 'old position is gone');
  });

  testWidgets('scrolling re-measures the badges on the next frame', (tester) async {
    await tester.pumpWidget(
      FlutterDevtoolsKit(
        config: const DevtoolsConfig(),
        child: MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                for (var i = 0; i < 30; i++)
                  TextButton(
                    key: ValueKey<String>('row_$i'),
                    onPressed: () {},
                    child: Text('Row $i'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await badgesOn(tester);
    final row0 = tester.getRect(find.byKey(const ValueKey<String>('row_0')));
    expect(Devtools.xray.result.nodes.map((n) => n.bounds), contains(row0));
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    final moved = tester.getRect(find.byKey(const ValueKey<String>('row_5')));
    final nodes = Devtools.xray.result.nodes.map((n) => n.bounds).toList();
    expect(nodes, contains(moved));
    expect(nodes.contains(row0), isFalse, reason: 'row 0 moved away');
  });

  testWidgets('toggling badges off stops all scanning work', (tester) async {
    await tester.pumpWidget(app(observer: true));
    await badgesOn(tester);
    Devtools.xray.toggleBadges();
    await tester.pumpAndSettle();
    final scheduledBefore = tester.binding.hasScheduledFrame;
    Devtools.xray.markStale();
    Devtools.xray.markDirty();
    expect(Devtools.xray.isSettling, isFalse);
    expect(tester.binding.hasScheduledFrame, scheduledBefore, reason: 'no frame requested');
    expect(badgeRects(tester), isEmpty);
  });
}
