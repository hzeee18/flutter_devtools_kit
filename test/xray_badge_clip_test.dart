import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app({bool behindBar = false}) => FlutterDevtoolsKit(
  config: const DevtoolsConfig(),
  child: MaterialApp(
    home: Scaffold(
      extendBodyBehindAppBar: behindBar,
      appBar: AppBar(
        title: const Text('Title'),
        actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.search), tooltip: 'Find')],
      ),
      body: ListView.builder(
        controller: _scroll,
        padding: behindBar ? const EdgeInsets.only(top: 0) : null,
        itemCount: 30,
        itemBuilder: (_, i) => SizedBox(
          height: 60,
          child: TextButton(onPressed: () {}, child: Text('item $i')),
        ),
      ),
    ),
  ),
);

late ScrollController _scroll;

Finder _badge(XrayNode n) => find.byKey(ValueKey<String>('devtools_xray_badge_${n.uid}'));

XrayNode _node(String label) =>
    Devtools.xray.result.nodes.firstWhere((n) => n.label == label && n.widgetType == 'TextButton');

void _insets(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 30, bottom: 20);
  tester.view.viewPadding = const FakeViewPadding(top: 30, bottom: 20);
  addTearDown(tester.view.reset);
}

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  testWidgets('items scrolled behind the AppBar: hidden, half-visible one is clipped', (
    tester,
  ) async {
    _insets(tester);
    _scroll = ScrollController();
    addTearDown(_scroll.dispose);
    await tester.pumpWidget(_app());
    final appBar = tester.getRect(find.byType(AppBar));
    expect(appBar.top, 0);
    // Row 0 (60px) scrolled 90px up: row 0 fully above the viewport, row 1 half.
    _scroll.jumpTo(90);
    await tester.pump();
    Devtools.xray.setShowBadges(true);
    await tester.pump();
    Devtools.xray.rescan();
    await tester.pump();

    final viewportTop = appBar.bottom;
    final gone = _node('item 0');
    final half = _node('item 1');
    // Row 0's raw bounds are above the viewport: not drawn, still listed.
    expect(gone.bounds.bottom, lessThan(viewportTop));
    expect(gone.onScreen, isFalse);
    expect(gone.visibleBounds, isNull);
    expect(_badge(gone), findsNothing);
    expect(Devtools.xray.visibleNodes.map((n) => n.uid), contains(gone.uid));

    // Row 1 straddles the AppBar's bottom edge: clipped to the visible part.
    expect(half.bounds.top, lessThan(viewportTop));
    expect(half.onScreen, isTrue);
    expect(half.visibleBounds!.top, closeTo(viewportTop, 0.6));
    expect(half.visibleBounds!.bottom, closeTo(half.bounds.bottom, 0.6));
    expect(_badge(half), findsOneWidget);
    final painted = tester.getRect(
      find.ancestor(of: _badge(half), matching: find.byType(ClipRect)).first,
    );
    expect(painted.top, greaterThanOrEqualTo(viewportTop - 0.6));
  });

  testWidgets('no badge ever paints over the status bar, AppBar or gesture bar', (tester) async {
    _insets(tester);
    _scroll = ScrollController();
    addTearDown(_scroll.dispose);
    await tester.pumpWidget(_app());
    _scroll.jumpTo(95);
    await tester.pump();
    Devtools.xray.setShowBadges(true);
    await tester.pump();
    Devtools.xray.rescan();
    await tester.pump();

    final appBar = tester.getRect(find.byType(AppBar));
    final badges = find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && k.value.startsWith('devtools_xray_badge_');
    });
    expect(badges, findsWidgets);
    for (final e in badges.evaluate()) {
      // The painted label is the clip box around the badge.
      final r = tester.getRect(
        find.ancestor(of: find.byWidget(e.widget), matching: find.byType(ClipRect)).first,
      );
      final id = (e.widget.key! as ValueKey<String>).value;
      final node = Devtools.xray.result.nodes.firstWhere(
        (n) => 'devtools_xray_badge_${n.uid}' == id,
      );
      expect(r.top, greaterThanOrEqualTo(30 - 0.6), reason: 'status bar: ${node.label}');
      expect(r.bottom, lessThanOrEqualTo(800 - 20 + 0.6), reason: 'gesture bar: ${node.label}');
      if (node.label != 'Find' && node.label != 'Title') {
        // Page content only below the AppBar.
        expect(r.top, greaterThanOrEqualTo(appBar.bottom - 0.6), reason: node.label);
      }
    }
    // Nothing in the inventory claims to be visible inside the status bar.
    for (final n in Devtools.xray.result.nodes.where((n) => n.onScreen)) {
      expect(n.visibleBounds!.top, greaterThanOrEqualTo(30 - 0.6), reason: '${n.label}');
      expect(n.visibleBounds!.bottom, lessThanOrEqualTo(780 + 0.6), reason: '${n.label}');
    }
  });

  testWidgets('AppBar actions still get a badge, inside the AppBar below the status bar', (
    tester,
  ) async {
    _insets(tester);
    _scroll = ScrollController();
    addTearDown(_scroll.dispose);
    await tester.pumpWidget(_app());
    Devtools.xray.setShowBadges(true);
    await tester.pump();
    Devtools.xray.rescan();
    await tester.pump();
    final appBar = tester.getRect(find.byType(AppBar));
    final find0 = Devtools.xray.result.nodes.firstWhere((n) => n.label == 'Find');
    expect(find0.onScreen, isTrue);
    final b = tester.getRect(
      find.ancestor(of: _badge(find0), matching: find.byType(ClipRect)).first,
    );
    expect(appBar.contains(b.topLeft), isTrue);
    expect(b.top, greaterThanOrEqualTo(30 - 0.6));
    expect(b.bottom, lessThanOrEqualTo(appBar.bottom + 0.6));
  });

  testWidgets('body extending behind the AppBar: the bar hides what it covers', (tester) async {
    _insets(tester);
    _scroll = ScrollController();
    addTearDown(_scroll.dispose);
    await tester.pumpWidget(_app(behindBar: true));
    final appBar = tester.getRect(find.byType(AppBar));
    // Content starts at y=0: row 0 sits fully under the bar (0..60 < bar bottom 86).
    Devtools.xray.rescan();
    final row0 = _node('item 0');
    final row1 = _node('item 1'); // 60..120, bar ends at 86: straddles
    final row2 = _node('item 2'); // 120..180: clear of the bar
    expect(appBar.bottom, greaterThan(60));
    expect(row0.onScreen, isFalse);
    expect(row1.onScreen, isTrue);
    expect(row1.visibleBounds!.top, closeTo(appBar.bottom, 0.6));
    expect(row2.visibleBounds, row2.bounds);
  });

  testWidgets('badge labels stay inside a clipped box (ClipRect ancestor)', (tester) async {
    _insets(tester);
    await tester.pumpWidget(
      FlutterDevtoolsKit(
        config: const DevtoolsConfig(),
        child: MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.only(top: 100),
              child: ClipRect(
                child: SizedBox(
                  width: 200,
                  height: 40,
                  child: OverflowBox(
                    maxHeight: 500,
                    alignment: Alignment.topLeft,
                    child: Column(
                      children: [
                        TextButton(onPressed: () {}, child: const Text('inside')),
                        const SizedBox(height: 200),
                        TextButton(onPressed: () {}, child: const Text('clipped away')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Devtools.xray.rescan();
    expect(_node('inside').onScreen, isTrue);
    expect(_node('clipped away').onScreen, isFalse);
    final vis = _node('inside').visibleBounds!;
    expect(vis.bottom, lessThanOrEqualTo(100 + 40 + 0.6));
  });
}
