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
    test('middle of the screen: full circle around the button', () {
      const center = Offset(200, 400);
      final o = offsetsFor(center);
      expectInside(center, o);
      // Items surround the button: both signs on both axes.
      expect(o.any((e) => e.dx > 1), isTrue);
      expect(o.any((e) => e.dx < -1), isTrue);
      expect(o.any((e) => e.dy > 1), isTrue);
      expect(o.any((e) => e.dy < -1), isTrue);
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
      expect(o.every((e) => e.dx < 0), isTrue);
      expectInside(center, o);
    });

    test('left edge, mid height: fans out to the right half', () {
      const center = Offset(half + 6, 400);
      final o = offsetsFor(center);
      expect(o.every((e) => e.dx > 0), isTrue);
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
          expect(o[i].distance, closeTo(RadialMath.radius, 0.001));
        }
      }
    });

    test('count 0 and 1', () {
      expect(offsetsFor(const Offset(100, 400), count: 0), isEmpty);
      final single = offsetsFor(const Offset(100, 400), count: 1);
      expect(single, hasLength(1));
      expect(single.single.distance, closeTo(RadialMath.radius, 0.001));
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
}
