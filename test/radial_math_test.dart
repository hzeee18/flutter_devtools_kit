import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const screen = Size(400, 800);
  const safe = EdgeInsets.only(top: 40, bottom: 30);
  const half = RadialMath.buttonSize / 2;

  List<Offset> offsetsFor(Offset center, {int count = 4}) =>
      RadialMath.itemOffsets(buttonCenter: center, screen: screen, safe: safe, count: count);

  void expectInside(Offset center, List<Offset> offsets) {
    final bounds = Rect.fromLTRB(
      safe.left,
      safe.top,
      screen.width - safe.right,
      screen.height - safe.bottom,
    );
    const r = RadialMath.itemSize / 2;
    for (final o in offsets) {
      final c = center + o;
      expect(
        bounds.inflate(0.5).contains(c - const Offset(r, r)),
        isTrue,
        reason: 'item at $c leaves screen',
      );
      expect(
        bounds.inflate(0.5).contains(c + const Offset(r, r)),
        isTrue,
        reason: 'item at $c leaves screen',
      );
    }
  }

  group('any position', () {
    test('middle of the screen: the full ring around the button', () {
      const center = Offset(200, 400);
      for (final n in <int>[5, 6]) {
        final l = RadialMath.itemLayout(buttonCenter: center, screen: screen, safe: safe, count: n);
        expect(l.sweep, closeTo(2 * math.pi, 1e-9));
        expect(l.offsets.any((e) => e.dx > 1) && l.offsets.any((e) => e.dx < -1), isTrue);
        expect(l.offsets.any((e) => e.dy > 1) && l.offsets.any((e) => e.dy < -1), isTrue);
        // A visible gap between neighbours and a clear gap to the main button.
        final o = l.offsets;
        for (var i = 0; i < o.length; i++) {
          final next = o[(i + 1) % o.length];
          expect(
            (o[i] - next).distance - RadialMath.itemSize,
            greaterThanOrEqualTo(RadialMath.neighbourGap - 0.01),
          );
          expect(
            o[i].distance - RadialMath.itemSize / 2 - half,
            greaterThanOrEqualTo(RadialMath.buttonGap - 0.01),
          );
        }
      }
      final l = RadialMath.itemLayout(buttonCenter: center, screen: screen, safe: safe, count: 5);
      final o = l.offsets;
      expectInside(center, o);
      // The same position always gives the same layout.
      expect(
        RadialMath.itemLayout(buttonCenter: center, screen: screen, safe: safe, count: 5).offsets,
        o,
      );
      for (var i = 0; i < o.length; i++) {
        for (var j = i + 1; j < o.length; j++) {
          expect((o[i] - o[j]).distance, greaterThanOrEqualTo(RadialMath.itemSize));
        }
      }
    });

    test('near an edge the arc points away from it, never off screen', () {
      const left = Offset(half + 2, 400);
      expect(offsetsFor(left).every((e) => e.dx >= -0.001), isTrue);
      final top = Offset(200, safe.top + half + 2);
      expect(offsetsFor(top).every((e) => e.dy >= -0.001), isTrue);
      expectInside(top, offsetsFor(top));
    });

    test('dense grid sweep: all items always inside the safe screen', () {
      for (var x = half; x <= screen.width - half; x += 30) {
        for (var y = safe.top + half; y <= screen.height - safe.bottom - half; y += 40) {
          final c = Offset(x, y);
          expectInside(c, offsetsFor(c));
        }
      }
    });
  });

  group('arc adapts to the edge', () {
    test('right edge, mid height: fans out to the left half', () {
      final center = Offset(screen.width - half - 6, 400);
      final o = offsetsFor(center);
      expect(o, hasLength(4));
      expect(o.every((e) => e.dx <= 0.001), isTrue);
      expectInside(center, o);
    });

    test('left edge, mid height: fans out to the right half', () {
      const center = Offset(half + 6, 400);
      final o = offsetsFor(center);
      expect(o.every((e) => e.dx >= -0.001), isTrue);
      expectInside(center, o);
    });

    test('near the top: arc rotates downwards', () {
      final center = Offset(screen.width - half - 6, safe.top + half);
      final o = offsetsFor(center);
      expect(o.every((e) => e.dy >= -0.001), isTrue);
      expect(o.every((e) => e.dx <= 0.001), isTrue);
      expectInside(center, o);
    });

    test('near the bottom: arc rotates upwards', () {
      const center = Offset(half + 6, 800 - 30 - half);
      final o = offsetsFor(center);
      expect(o.every((e) => e.dy <= 0.001), isTrue);
      expect(o.every((e) => e.dx >= -0.001), isTrue);
      expectInside(center, o);
    });

    test('every corner and edge keeps all items fully on screen', () {
      for (final x in <double>[half + 6, 200, screen.width - half - 6]) {
        for (final y in <double>[safe.top + half, 200, 400, 600, 800 - safe.bottom - half]) {
          final center = Offset(x, y);
          expectInside(center, offsetsFor(center));
        }
      }
    });

    test('items are spread out and do not overlap', () {
      for (final center in <Offset>[
        const Offset(half + 6, 400),
        Offset(screen.width - half - 6, 800 - 30 - half),
      ]) {
        final o = offsetsFor(center);
        for (var i = 0; i < o.length; i++) {
          for (var j = i + 1; j < o.length; j++) {
            expect(
              (o[i] - o[j]).distance,
              greaterThanOrEqualTo(RadialMath.itemSize),
              reason: 'items $i and $j overlap at $center',
            );
          }
          // Same ring for every item, clear of the main button.
          expect(o[i].distance, closeTo(o.first.distance, 0.001));
          expect(o[i].distance, greaterThanOrEqualTo(RadialMath.ringRadius() - 0.001));
        }
      }
    });

    test('count 0 and 1', () {
      expect(offsetsFor(const Offset(100, 400), count: 0), isEmpty);
      final single = offsetsFor(const Offset(100, 400), count: 1);
      expect(single, hasLength(1));
      expect(single.single.distance, closeTo(RadialMath.ringRadius(), 0.001));
    });
  });

  group('position helpers', () {
    test('clamp keeps the button inside the safe area', () {
      final p = RadialMath.clamp(topLeft: const Offset(-50, -50), screen: screen, safe: safe);
      expect(p, const Offset(0, 40));
      final q = RadialMath.clamp(topLeft: const Offset(999, 999), screen: screen, safe: safe);
      expect(q.dx, screen.width - RadialMath.buttonSize);
      expect(q.dy, screen.height - safe.bottom - RadialMath.buttonSize);
    });

    test('no snapping API: clamp leaves a mid-screen position untouched', () {
      const p = Offset(180, 400);
      expect(RadialMath.clamp(topLeft: p, screen: screen, safe: safe), p);
    });

    test('angles stay finite on a tiny screen (best effort)', () {
      final o = RadialMath.itemOffsets(
        buttonCenter: const Offset(30, 30),
        screen: const Size(80, 80),
        safe: EdgeInsets.zero,
        count: 4,
      );
      expect(o, hasLength(4));
      expect(o.every((e) => e.dx.isFinite && e.dy.isFinite), isTrue);
      expect(math.pi, isNotNull);
    });
  });

  group('5 items (Network, Logs, DB, Xray, Router)', () {
    void expectSpread(Offset center, List<Offset> o) {
      expect(o, hasLength(5));
      for (var i = 0; i < o.length; i++) {
        for (var j = i + 1; j < o.length; j++) {
          expect(
            (o[i] - o[j]).distance,
            greaterThanOrEqualTo(RadialMath.itemSize),
            reason: 'items $i and $j overlap at $center',
          );
        }
        // Clears the main button.
        expect(o[i].distance, greaterThanOrEqualTo(RadialMath.ringRadius() - 0.001));
      }
    }

    test('radius is computed: tighter than the old fixed 96, still clears the button', () {
      const c = Offset(200, 400);
      final l = RadialMath.itemLayout(buttonCenter: c, screen: screen, safe: safe, count: 5);
      expect(l.radius, lessThan(80));
      expect(
        l.radius,
        greaterThanOrEqualTo(RadialMath.buttonSize / 2 + RadialMath.itemSize / 2 + 8 - 0.001),
      );
    });

    test('near an edge or corner the ring narrows to an arc', () {
      for (final c in <Offset>[
        const Offset(half + 6, 400),
        Offset(screen.width - half - 6, 400),
        const Offset(half + 6, 40 + half + 6),
      ]) {
        final l = RadialMath.itemLayout(buttonCenter: c, screen: screen, safe: safe, count: 5);
        expect(l.sweep, lessThan(2 * math.pi), reason: '$c');
        expectInside(c, l.offsets);
      }
    });

    test('center: inside and non-overlapping', () {
      const c = Offset(200, 400);
      final o = offsetsFor(c, count: 5);
      expectInside(c, o);
      expectSpread(c, o);
    });

    test('6 items fit at the centre, edges and corners', () {
      for (final x in <double>[half, 200, screen.width - half]) {
        for (final y in <double>[safe.top + half, 400, 800 - safe.bottom - half]) {
          final c = Offset(x, y);
          final o = offsetsFor(c, count: 6);
          expectInside(c, o);
          for (var i = 0; i < o.length; i++) {
            for (var j = i + 1; j < o.length; j++) {
              expect((o[i] - o[j]).distance, greaterThanOrEqualTo(RadialMath.itemSize));
            }
          }
        }
      }
    });

    test('every edge and corner keeps 5 items on screen without overlap', () {
      for (final x in <double>[half, half + 6, 200, screen.width - half - 6, screen.width - half]) {
        for (final y in <double>[safe.top + half, 200, 400, 600, 800 - safe.bottom - half]) {
          final c = Offset(x, y);
          final o = offsetsFor(c, count: 5);
          expectInside(c, o);
          expectSpread(c, o);
        }
      }
    });

    test('dense grid sweep', () {
      for (var x = half; x <= screen.width - half; x += 30) {
        for (var y = safe.top + half; y <= screen.height - safe.bottom - half; y += 40) {
          final c = Offset(x, y);
          final o = offsetsFor(c, count: 5);
          expectInside(c, o);
          expectSpread(c, o);
        }
      }
    });

    test('edges fan away from the edge', () {
      expect(
        offsetsFor(const Offset(half + 6, 400), count: 5).every((e) => e.dx >= -0.001),
        isTrue,
      );
      expect(
        offsetsFor(Offset(screen.width - half - 6, 400), count: 5).every((e) => e.dx <= 0.001),
        isTrue,
      );
    });
  });

  group('openCenter: the button steps away from the wall while open', () {
    const safe6 = EdgeInsets.only(top: 47, bottom: 34);
    const screen6 = Size(390, 844);

    double radiusAt(Offset center, int count) => RadialMath.itemLayout(
      buttonCenter: center,
      screen: screen6,
      safe: safe6,
      count: count,
    ).radius;

    test('parked against the right edge: the ring stops having to grow', () {
      const parked = Offset(362, 420); // button hugging the right edge
      final open = RadialMath.openCenter(
        parked: parked,
        screen: screen6,
        safe: safe6,
        count: 6,
      );
      expect(open.dx, lessThan(parked.dx), reason: 'should move inward, away from the edge');
      expect(open.dy, parked.dy, reason: 'only the crowded axis moves');
      // The whole point: a far smaller ring than fanning from the wall.
      expect(radiusAt(parked, 6), greaterThan(130));
      expect(radiusAt(open, 6), lessThan(80));
    });

    test('already roomy: the button does not move at all', () {
      const parked = Offset(195, 420); // middle of the screen
      expect(
        RadialMath.openCenter(parked: parked, screen: screen6, safe: safe6, count: 6),
        parked,
      );
    });

    test('every edge and corner ends up with the full ring', () {
      for (final parked in <Offset>[
        const Offset(362, 420), // right
        const Offset(28, 420), // left
        const Offset(195, 81), // top
        const Offset(195, 782), // bottom
        const Offset(362, 782), // bottom-right corner
        const Offset(28, 81), // top-left corner
      ]) {
        final open = RadialMath.openCenter(
          parked: parked,
          screen: screen6,
          safe: safe6,
          count: 6,
        );
        expect(
          radiusAt(open, 6),
          lessThan(80),
          reason: 'parked at $parked still fans wide from $open',
        );
      }
    });

    test('tiny screen: falls back to the parked centre instead of going off screen', () {
      const tiny = Size(200, 200);
      const parked = Offset(100, 100);
      expect(
        RadialMath.openCenter(parked: parked, screen: tiny, safe: EdgeInsets.zero, count: 6),
        parked,
      );
    });
  });
}
