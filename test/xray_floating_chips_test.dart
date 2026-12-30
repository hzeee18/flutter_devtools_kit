import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

int _pressed = 0;

Widget _app() => FlutterDevtoolsKit(
  config: const DevtoolsConfig(xray: XrayConfig(autoRescanInterval: null)),
  child: MaterialApp(
    home: Scaffold(
      appBar: AppBar(title: const Text('Title')),
      body: Center(
        child: TextButton(onPressed: () => _pressed++, child: const Text('Pick me')),
      ),
    ),
  ),
);

const _chip = ValueKey<String>('devtools_xray_pick_chip');
const _clear = ValueKey<String>('devtools_xray_pick_chip_clear');

void _view(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 30, bottom: 20);
  tester.view.viewPadding = const FakeViewPadding(top: 30, bottom: 20);
  addTearDown(tester.view.reset);
}

Future<void> _pickOne(WidgetTester tester) async {
  Devtools.xray.rescan();
  Devtools.xray.pick(Devtools.xray.result.nodes.firstWhere((n) => n.label == 'Pick me'));
  await tester.pump();
}

void main() {
  setUp(() {
    Devtools.reset();
    _pressed = 0;
  });
  tearDown(Devtools.reset);

  group('"N selected" chip', () {
    testWidgets('compact, default is bottom-centre and clear of the AppBar', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app());
      await _pickOne(tester);
      final appBar = tester.getRect(find.byType(AppBar));
      final chip = tester.getRect(find.byKey(_chip));
      expect(chip.overlaps(appBar), isFalse);
      expect(chip.center.dx, closeTo(200, 2));
      expect(chip.bottom, lessThanOrEqualTo(800 - 20));
      expect(chip.bottom, greaterThan(600));
      // Small, but the clear button keeps a 44px touch target.
      expect(chip.height, lessThan(44));
      final clear = tester.getRect(find.byKey(_clear));
      expect(clear.width, greaterThanOrEqualTo(44));
      expect(clear.height, greaterThanOrEqualTo(44));
      // Full wording is the tooltip.
      expect(find.byTooltip('1 selected'), findsOneWidget);
    });

    testWidgets('drag: free placement (no snap), remembered, taps do not fire', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app());
      await _pickOne(tester);
      final before = Devtools.xray.result.scannedAt;
      await tester.drag(find.byKey(_clear), const Offset(-60, -300));
      await tester.pump();
      final moved = tester.getRect(find.byKey(_chip));
      // Dropped where it was released, not snapped to an edge or corner.
      expect(moved.center.dx, closeTo(200 - 60, 8)); // minus the drag slop
      expect(moved.center.dy, closeTo(tester.getRect(find.byKey(_chip)).center.dy, 0.1));
      expect(moved.left, greaterThan(10));
      expect(Devtools.pickChipOffset, isNotNull);
      // The drag fired neither Clear nor Open, and caused no rescan.
      expect(Devtools.xray.pickCount, 1);
      expect(Devtools.xray.result.scannedAt, before);
      // A tap still works.
      await tester.tap(find.byKey(_clear));
      await tester.pump();
      expect(Devtools.xray.pickCount, 0);
    });

    testWidgets('drag far past the screen is clamped inside the safe area', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app());
      await _pickOne(tester);
      await tester.drag(find.byKey(_clear), const Offset(3000, -3000));
      await tester.pump();
      var r = tester.getRect(find.byKey(_chip));
      expect(r.right, lessThanOrEqualTo(400 + 0.5));
      expect(r.top, greaterThanOrEqualTo(30 - 0.5));
      await tester.drag(find.byKey(_clear), const Offset(-3000, 3000), warnIfMissed: false);
      await tester.pump();
      r = tester.getRect(find.byKey(_chip));
      expect(r.left, greaterThanOrEqualTo(-0.5));
      expect(r.bottom, lessThanOrEqualTo(800 - 20 + 0.5));
    });

    testWidgets('it does not block the app outside the chip', (tester) async {
      _view(tester);
      await tester.pumpWidget(_app());
      await _pickOne(tester);
      await tester.tap(find.text('Pick me'));
      expect(_pressed, 1);
    });
  });

  group('locate bar', () {
    testWidgets('default is bottom-centre, clear of the AppBar, and it can be dragged', (
      tester,
    ) async {
      _view(tester);
      await tester.pumpWidget(_app());
      Devtools.xray.rescan();
      final node = Devtools.xray.result.nodes.firstWhere((n) => n.label == 'Pick me');
      await Devtools.xray.locate(node);
      await tester.pump(const Duration(milliseconds: 100));
      final appBar = tester.getRect(find.byType(AppBar));
      final bar = find.ancestor(
        of: find.byKey(const ValueKey<String>('devtools_xray_locate_id')),
        matching: find.byType(Material),
      );
      final r = tester.getRect(bar.first);
      expect(r.overlaps(appBar), isFalse);
      expect(r.bottom, lessThanOrEqualTo(800 - 20));
      expect(r.height, lessThan(60)); // slim
      for (final k in ['back', 'pick', 'replay']) {
        final b = tester.getRect(find.byKey(ValueKey<String>('devtools_xray_locate_$k')));
        expect(b.width, greaterThanOrEqualTo(44));
        expect(b.height, greaterThanOrEqualTo(44));
      }

      // Drag by its id label: moves, clamps, fires nothing.
      await tester.drag(
        find.byKey(const ValueKey<String>('devtools_xray_locate_id')),
        const Offset(0, -2000),
      );
      await tester.pump();
      final top = tester.getRect(bar.first);
      expect(top.top, greaterThanOrEqualTo(30 - 0.5));
      expect(top.top, lessThan(r.top));
      expect(Devtools.locateBarOffset, isNotNull);
      expect(Devtools.xray.locating, isNotNull); // Back was not triggered
    });
  });
}
