import 'package:flutter/painting.dart' show EdgeInsets;
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

/// Pure geometry for the radial menu (unit-testable without widgets).
class RadialMath {
  const RadialMath._();

  static const double buttonSize = 56;
  static const double itemSize = 44;
  static const double radius = 96;
  static const double edgeMargin = 6;

  /// Sweeps tried in order: widest first, then narrower for corners.
  static const List<double> _sweeps = <double>[
    2 * math.pi, // full circle (button in the middle of the screen)
    270 * math.pi / 180,
    210 * math.pi / 180,
    150 * math.pi / 180,
    120 * math.pi / 180,
    90 * math.pi / 180,
  ];

  /// Offsets (relative to the button center) of [count] items fanned on an arc
  /// that keeps every item fully inside [screen] minus [safe] padding.
  static List<Offset> itemOffsets({
    required Offset buttonCenter,
    required Size screen,
    required EdgeInsets safe,
    required int count,
    double radius = RadialMath.radius,
    double itemSize = RadialMath.itemSize,
  }) {
    if (count <= 0) return const <Offset>[];
    final bounds = Rect.fromLTRB(
      safe.left + edgeMargin,
      safe.top + edgeMargin,
      screen.width - safe.right - edgeMargin,
      screen.height - safe.bottom - edgeMargin,
    );
    final toCenter = (screen.center(Offset.zero) - buttonCenter);
    final ideal = toCenter.distance < 1 ? math.pi : toCenter.direction;

    // 16 candidate directions, closest to "toward the screen center" first.
    final candidates = List<double>.generate(16, (i) => i * math.pi / 8)
      ..sort((a, b) => _angleDelta(a, ideal).compareTo(_angleDelta(b, ideal)));

    List<Offset> layout(double mid, double sweep) {
      if (count == 1) return <Offset>[Offset.fromDirection(mid, radius)];
      if (sweep >= 2 * math.pi - 1e-9) {
        // Full circle: even spacing, first item pointing "up-ish" from mid.
        final step = 2 * math.pi / count;
        return <Offset>[
          for (var i = 0; i < count; i++) Offset.fromDirection(mid + step * i, radius),
        ];
      }
      final step = sweep / (count - 1);
      return <Offset>[
        for (var i = 0; i < count; i++) Offset.fromDirection(mid - sweep / 2 + step * i, radius),
      ];
    }

    // Half a pixel of tolerance absorbs float noise for items sitting exactly
    // on an axis (e.g. 180 degrees) when the button hugs a corner.
    final tolerant = bounds.inflate(0.5);
    bool fits(List<Offset> offsets) => offsets.every((o) {
      final c = buttonCenter + o;
      return tolerant.contains(c - Offset(itemSize / 2, itemSize / 2)) &&
          tolerant.contains(c + Offset(itemSize / 2, itemSize / 2));
    });

    for (final sweep in _sweeps) {
      for (final mid in candidates) {
        final offsets = layout(mid, sweep);
        if (fits(offsets)) return offsets;
      }
    }
    // Tiny screens: best effort, pointing at the screen center.
    return layout(ideal, _sweeps.last);
  }

  static double _angleDelta(double a, double b) {
    var d = (a - b) % (2 * math.pi);
    if (d > math.pi) d = 2 * math.pi - d;
    return d.abs();
  }

  /// Clamps a button top-left so it stays inside the safe area.
  static Offset clamp({
    required Offset topLeft,
    required Size screen,
    required EdgeInsets safe,
    double size = buttonSize,
  }) {
    final minX = safe.left;
    final maxX = math.max(minX, screen.width - safe.right - size);
    final minY = safe.top;
    final maxY = math.max(minY, screen.height - safe.bottom - size);
    return Offset(topLeft.dx.clamp(minX, maxX), topLeft.dy.clamp(minY, maxY));
  }
}
