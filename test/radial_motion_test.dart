import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

const Key _main = ValueKey<String>('devtools_radial_main');
Key _item(String id) => ValueKey<String>('devtools_radial_item_$id');
const _ids = <String>['network', 'logs', 'db', 'xray', 'router'];

Widget _app() => const FlutterDevtoolsKit(
  config: DevtoolsConfig(),
  child: MaterialApp(
    home: Scaffold(body: Center(child: Text('app'))),
  ),
);

/// Angle between two vectors in degrees (0..180).
double _angleBetween(Offset a, Offset b) {
  final d = (a.direction - b.direction).abs() % (2 * math.pi);
  return (d > math.pi ? 2 * math.pi - d : d) * 180 / math.pi;
}

Future<void> _step(WidgetTester tester, int ms) => tester.pump(Duration(milliseconds: ms));

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  testWidgets('items swing along an arc, they do not slide on the straight line', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    final c = tester.getCenter(find.byKey(_main));

    // Final slots.
    await tester.tap(find.byKey(_main));
    await tester.pump();
    await _step(tester, 600);
    final finals = <String, Offset>{
      for (final id in _ids) id: tester.getCenter(find.byKey(_item(id))) - c,
    };
    await tester.tap(find.byKey(_main));
    await tester.pump();
    await _step(tester, 600);
    expect(find.byKey(_item('network')), findsNothing);

    // Reopen and sample the leading item mid-flight.
    await tester.tap(find.byKey(_main));
    await tester.pump();
    var maxDeviation = 0.0;
    var lastRadius = 0.0;
    var maxRadiusRatio = 0.0;
    for (var i = 0; i < 20; i++) {
      await _step(tester, 16);
      final f = find.byKey(_item('network'));
      if (f.evaluate().isEmpty) continue;
      final pos = tester.getCenter(f) - c;
      final target = finals['network']!;
      maxDeviation = math.max(maxDeviation, _angleBetween(pos, target));
      maxRadiusRatio = math.max(maxRadiusRatio, pos.distance / target.distance);
      // The radius only grows while opening (tucked under the button first).
      expect(pos.distance, greaterThanOrEqualTo(lastRadius - 0.5));
      lastRadius = pos.distance;
    }
    // On a straight line the angle to the final slot would be ~0 all the way.
    expect(maxDeviation, greaterThan(15), reason: 'items should swing around the button');
    // The radius itself does not bounce out of the ring.
    expect(maxRadiusRatio, lessThan(1.05));

    // Settled: every item sits on its slot, upright.
    await _step(tester, 600);
    for (final id in _ids) {
      final pos = tester.getCenter(find.byKey(_item(id))) - c;
      expect((pos - finals[id]!).distance, lessThan(0.5), reason: id);
    }
  });

  testWidgets('overshoot is a subtle detent, then it settles', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    final c = tester.getCenter(find.byKey(_main));
    await tester.tap(find.byKey(_main));
    await tester.pump();
    await _step(tester, 700);
    final target = tester.getCenter(find.byKey(_item('network'))) - c;
    await tester.tap(find.byKey(_main));
    await tester.pump();
    await _step(tester, 600);
    await tester.tap(find.byKey(_main));
    await tester.pump();
    // How far past its slot (in angle) the item ever gets while swinging in.
    var maxPast = 0.0;
    var prev = 999.0;
    for (var i = 0; i < 30; i++) {
      await _step(tester, 16);
      final f = find.byKey(_item('network'));
      if (f.evaluate().isEmpty) continue;
      final pos = tester.getCenter(f) - c;
      final delta = _angleBetween(pos, target);
      if (delta > prev + 0.1 && delta < 90) maxPast = math.max(maxPast, delta);
      prev = delta;
    }
    expect(maxPast, lessThan(8), reason: 'a hair of overshoot, not a bounce');
  });

  testWidgets('stagger: the first item leads and the last one follows', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    final c = tester.getCenter(find.byKey(_main));
    await tester.tap(find.byKey(_main));
    await tester.pump();
    await _step(tester, 110);
    final first = find.byKey(_item(_ids.first));
    final last = find.byKey(_item(_ids.last));
    expect(first, findsOneWidget);
    // Not started yet, or clearly behind the first one.
    final firstR = (tester.getCenter(first) - c).distance;
    final lastR = last.evaluate().isEmpty ? 0.0 : (tester.getCenter(last) - c).distance;
    expect(firstR, greaterThan(lastR));
    await _step(tester, 600);
  });

  testWidgets('closing folds back in reverse order and is faster than opening', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.tap(find.byKey(_main));
    await tester.pump();
    await _step(tester, 700);

    await tester.tap(find.byKey(_main)); // close
    await tester.pump();
    await _step(tester, 175);
    // The last item folds first; the first item is still out.
    expect(find.byKey(_item('router')), findsNothing);
    expect(find.byKey(_item('network')), findsOneWidget);
    await _step(tester, 75); // 250 ms in: everything closed (opening takes ~320)
    for (final id in _ids) {
      expect(find.byKey(_item(id)), findsNothing, reason: id);
    }
  });

  testWidgets('interrupting the opening reverses from where it is, without a jump', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    final c = tester.getCenter(find.byKey(_main));
    await tester.tap(find.byKey(_main));
    await tester.pump();
    await _step(tester, 120);
    final before = tester.getCenter(find.byKey(_item('network'))) - c;
    expect(before.distance, greaterThan(5));

    await tester.tap(find.byKey(_main)); // reverse mid-way
    await tester.pump();
    await _step(tester, 16);
    final after = tester.getCenter(find.byKey(_item('network'))) - c;
    // One frame later it is close to where it was (no snap to the end or start)...
    expect((after - before).distance, lessThan(30));
    // ...and heading back toward the button.
    expect(after.distance, lessThan(before.distance + 0.5));
    await _step(tester, 400);
    expect(find.byKey(_item('network')), findsNothing);
  });

  test('swingOffset: angle and radius both interpolate', () {
    const target = Offset(96, 0);
    final start = RadialMath.swingOffset(target: target, radial: 0, swing: 0);
    expect(start.distance, 0);
    final mid = RadialMath.swingOffset(target: target, radial: 0.5, swing: 0.5);
    expect(mid.distance, closeTo(48, 1e-6));
    expect(_angleBetween(mid, target), greaterThan(30));
    final end = RadialMath.swingOffset(target: target, radial: 1, swing: 1);
    expect((end - target).distance, lessThan(1e-6));
  });

  testWidgets('no plate behind the icons: only the scrim, the items and the button', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.tap(find.byKey(_main));
    await tester.pump();
    await _step(tester, 500);
    expect(find.byKey(const ValueKey<String>('devtools_radial_tray')), findsNothing);
  });
}
