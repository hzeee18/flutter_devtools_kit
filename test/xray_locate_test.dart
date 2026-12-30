import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

const _mainKey = ValueKey<String>('devtools_radial_main');

class _Shift extends StatefulWidget {
  const _Shift({required this.child});
  final Widget child;

  @override
  State<_Shift> createState() => _ShiftState();
}

class _ShiftState extends State<_Shift> {
  double top = 40;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(height: top),
      widget.child,
      TextButton(onPressed: () => setState(() => top += 100), child: const Text('Shift')),
    ],
  );
}

/// The locate highlight pulses for as long as it is up, so `pumpAndSettle`
/// would wait forever. Advance a fixed stretch of frames instead.
Future<void> _pumpFor(WidgetTester tester, [int ms = 1000]) async {
  for (var elapsed = 0; elapsed < ms; elapsed += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

XrayNode _node(String label) =>
    Devtools.xray.result.nodes.firstWhere((n) => n.label == label && n.widgetType != 'Tab');

Widget _kit(Widget home) => FlutterDevtoolsKit(
  config: const DevtoolsConfig(),
  child: MaterialApp(home: home),
);

Future<void> _openInventory(WidgetTester tester) async {
  await tester.tap(find.byKey(_mainKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.longPress(find.byKey(const ValueKey<String>('devtools_radial_item_xray')));
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('XrayController.locate', () {
    testWidgets('re-resolves current bounds instead of trusting the old scan', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: _Shift(
              child: TextButton(onPressed: () {}, child: const Text('Target')),
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final stale = _node('Target');
      await tester.tap(find.text('Shift')); // the app repaints, nobody rescans
      await tester.pump();
      final st = await Devtools.xray.locate(stale);
      expect(st.status, XrayLocateStatus.found);
      final actual = tester.getRect(find.widgetWithText(TextButton, 'Target'));
      expect(st.bounds!.top, closeTo(actual.top, 1));
      expect(st.bounds!.top, isNot(closeTo(stale.bounds.top, 1)));
      expect(st.scrolled, isFalse);
    });

    testWidgets('built but scrolled out: scrolls it into view, then highlights', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: SingleChildScrollView(
              controller: controller,
              child: Column(
                children: [
                  for (var i = 0; i < 40; i++)
                    SizedBox(
                      height: 80,
                      child: TextButton(onPressed: () {}, child: Text('row $i')),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final far = _node('row 30');
      expect(far.onScreen, isFalse);
      expect(controller.offset, 0);

      final future = Devtools.xray.locate(far);
      await _pumpFor(tester);
      final st = await future;
      expect(st.status, XrayLocateStatus.found);
      expect(st.scrolled, isTrue);
      expect(controller.offset, greaterThan(0));
      final actual = tester.getRect(find.widgetWithText(TextButton, 'row 30'));
      expect(st.bounds!.top, closeTo(actual.top, 1));
      final screen = Offset.zero & (tester.view.physicalSize / tester.view.devicePixelRatio);
      expect(screen.contains(st.bounds!.center), isTrue);
    });

    testWidgets('off screen with nothing to scroll: says so, no highlight', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: Stack(
              children: [
                Transform.translate(
                  offset: const Offset(5000, 0),
                  child: TextButton(onPressed: () {}, child: const Text('Far away')),
                ),
              ],
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final node = _node('Far away');
      expect(node.onScreen, isFalse);
      final st = await Devtools.xray.locate(node);
      expect(st.status, XrayLocateStatus.offScreen);
      expect(st.bounds, isNull);
    });

    testWidgets('gone: the widget was rebuilt away', (tester) async {
      var show = true;
      late StateSetter set;
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                set = setState;
                return Column(
                  children: [
                    if (show) TextButton(onPressed: () {}, child: const Text('Vanishing')),
                  ],
                );
              },
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final node = _node('Vanishing');
      set(() => show = false);
      await tester.pump();
      final st = await Devtools.xray.locate(node);
      expect(st.status, XrayLocateStatus.gone);
      expect(st.bounds, isNull);
    });

    testWidgets('gone: the route changed (page covered by an opaque route)', (tester) async {
      await tester.pumpWidget(
        _kit(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('next')))),
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final node = _node('Go');
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect((await Devtools.xray.locate(node)).status, XrayLocateStatus.gone);
    });

    testWidgets('a navigation clears a highlight that is already showing', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: TextButton(onPressed: () {}, child: const Text('A')),
          ),
        ),
      );
      Devtools.xray.setShowBadges(true);
      await Devtools.xray.locate(_node('A'));
      expect(Devtools.xray.locating, isNotNull);
      Devtools.xray.markStale();
      expect(Devtools.xray.locating, isNull);
    });
  });

  group('locate UI', () {
    var alphaTaps = 0;
    Widget page() => _kit(
      Scaffold(
        body: Column(
          children: [
            TextButton(onPressed: () => alphaTaps++, child: const Text('Alpha')),
            TextButton(onPressed: () {}, child: const Text('Beta')),
          ],
        ),
      ),
    );

    testWidgets('the highlight keeps pulsing instead of freezing', (tester) async {
      await tester.pumpWidget(page());
      await _openInventory(tester);
      Devtools.xray.rescan();
      await tester.pump();
      final beta = _node('Beta');
      await tester.enterText(find.byKey(const ValueKey<String>('devtools_xray_search')), 'beta');
      await tester.pump();

      await tester.tap(find.byKey(ValueKey<String>('devtools_xray_locate_${beta.uid}')));
      await tester.pump();
      // Well past the entry animation: nothing else on screen animates here, so
      // a scheduled frame means the outline itself is still breathing.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey<String>('devtools_xray_locate')), findsOneWidget);
      expect(
        tester.binding.hasScheduledFrame,
        isTrue,
        reason: 'the outline froze: the pulse should keep running',
      );
    });

    testWidgets('row locate hides the page, draws the highlight, Back returns', (tester) async {
      await tester.pumpWidget(page());
      await _openInventory(tester);
      Devtools.xray.rescan();
      await tester.pump();
      final beta = _node('Beta');
      await tester.enterText(find.byKey(const ValueKey<String>('devtools_xray_search')), 'beta');
      await tester.pump();

      await tester.tap(find.byKey(ValueKey<String>('devtools_xray_locate_${beta.uid}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey<String>('devtools_xray_locate')), findsOneWidget);
      expect(find.byKey(ValueKey<String>('devtools_xray_locate_${beta.uid}')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('devtools_xray_locate_id'))).data,
        beta.primaryId,
      );
      expect(Devtools.xray.locating!.status, XrayLocateStatus.found);

      // View-only: a tap on the dimmed app never reaches it.
      alphaTaps = 0;
      await tester.tapAt(tester.getCenter(find.text('Alpha'), warnIfMissed: false));
      await tester.pump();
      expect(alphaTaps, 0);

      // Persistent: no timeout, no fade, still drawn after a long time.
      await tester.pump(const Duration(seconds: 30));
      expect(find.byKey(const ValueKey<String>('devtools_xray_locate')), findsOneWidget);
      expect(Devtools.xray.locating, isNotNull);
      expect(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter.runtimeType.toString() == '_DimPainter',
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_locate_back')));
      await tester.pumpAndSettle();
      expect(Devtools.xray.locating, isNull);
      expect(find.byKey(const ValueKey<String>('devtools_xray_locate')), findsNothing);
      // The Xray page is back with its search intact.
      expect(find.byKey(ValueKey<String>('devtools_xray_locate_${beta.uid}')), findsOneWidget);
      expect(Devtools.xray.query, 'beta');
    });

    testWidgets('leaving locate mode restores taps on the app', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: TextButton(onPressed: () => alphaTaps++, child: const Text('Alpha')),
          ),
        ),
      );
      Devtools.xray.rescan();
      alphaTaps = 0;
      await Devtools.xray.locate(_node('Alpha'));
      await tester.pump();
      await tester.tapAt(tester.getCenter(find.text('Alpha')));
      expect(alphaTaps, 0);
      Devtools.xray.clearLocate();
      await tester.pump();
      await tester.tap(find.text('Alpha'));
      expect(alphaTaps, 1);
    });

    testWidgets('scrolled out of a lazy list says so (not "gone") and can scroll back', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: ListView.builder(
              controller: controller,
              itemCount: 200,
              itemBuilder: (_, i) => SizedBox(
                height: 80,
                child: TextButton(onPressed: () {}, child: Text('lazy $i')),
              ),
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final item = _node('lazy 2');
      controller.jumpTo(6000); // the element of row 2 is destroyed
      await tester.pump();
      expect(item.element!.target?.mounted ?? false, isFalse);

      final st = await Devtools.xray.locate(item);
      expect(st.status, XrayLocateStatus.scrolledOut);
      await tester.pump();
      final msg = tester.widget<Text>(
        find.byKey(const ValueKey<String>('devtools_xray_locate_message')),
      );
      expect(msg.data, const DevtoolsStringsEn().xrayLocateScrolledOut);
      expect(msg.data, isNot(const DevtoolsStringsEn().xrayLocateGone));

      // "Scroll to it": animates back, rebuilds, highlights the right row.
      final future = Devtools.xray.scrollToAndLocate(item);
      await _pumpFor(tester);
      final back = await future;
      expect(back.status, XrayLocateStatus.found);
      final actual = tester.getRect(find.widgetWithText(TextButton, 'lazy 2'));
      expect(back.bounds!.top, closeTo(actual.top, 1));
      expect(back.node.label, 'lazy 2');
    });

    testWidgets('a route change is "gone", with the gone message', (tester) async {
      await tester.pumpWidget(
        _kit(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('next')))),
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final node = _node('Go');
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      await Devtools.xray.locate(node);
      await tester.pump();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey<String>('devtools_xray_locate_message')))
            .data,
        const DevtoolsStringsEn().xrayLocateGone,
      );
    });

    testWidgets('gone widget shows the message and no outline', (tester) async {
      await tester.pumpWidget(page());
      await _openInventory(tester);
      Devtools.xray.rescan();
      await tester.pump();
      final alpha = _node('Alpha');
      final stale = XrayNode(
        uid: alpha.uid,
        widgetType: alpha.widgetType,
        screenName: alpha.screenName,
        suggestedId: alpha.suggestedId,
        bounds: alpha.bounds,
        depth: alpha.depth,
        label: 'Alpha',
      ); // no live element: as if rebuilt away
      await Devtools.xray.locate(stale);
      await tester.pump();
      final msg = find.byKey(const ValueKey<String>('devtools_xray_locate_message'));
      expect(tester.widget<Text>(msg).data, const DevtoolsStringsEn().xrayLocateGone);
      expect(
        find
            .byType(CustomPaint)
            .evaluate()
            .where(
              (e) =>
                  e.widget is CustomPaint &&
                  (e.widget as CustomPaint).painter.runtimeType.toString() == '_DimPainter',
            ),
        isEmpty,
      );
    });

    testWidgets('badge sheet has a locate button too', (tester) async {
      await tester.pumpWidget(page());
      Devtools.xray.setShowBadges(true);
      await tester.pump();
      final alpha = _node('Alpha');
      await tester.tap(find.byKey(ValueKey<String>('devtools_xray_badge_${alpha.uid}')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_sheet_locate')));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('devtools_xray_sheet')), findsNothing);
      expect(find.byKey(const ValueKey<String>('devtools_xray_locate')), findsOneWidget);
      // Opened from the badge sheet: no Xray page waits, so the button says Close.
      expect(find.text(const DevtoolsStringsEn().xrayLocateBack), findsNothing);
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_locate_back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('devtools_xray_locate')), findsNothing);
    });
  });
}
