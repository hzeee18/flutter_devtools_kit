import 'package:flutter/painting.dart' show EdgeInsets;
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

/// Where the items sit: [offsets] from the button centre on an arc of [sweep]
/// radians around direction [mid] at distance [radius].
class RadialLayout {
  const RadialLayout(this.offsets, this.mid, this.sweep, this.radius);

  final List<Offset> offsets;
  final double mid;
  final double sweep;
  final double radius;
}

/// Pure geometry for the radial menu (unit-testable without widgets).
class RadialMath {
  const RadialMath._();

  static const double buttonSize = 56;
  static const double itemSize = 52;

  /// Visible gap kept between neighbouring items on the ring.
  static const double neighbourGap = 20;

  /// Fallback ring radius when nothing else applies. The real radius is computed
  /// per layout (see [ringRadius]): as small as clearing the button and keeping
  /// neighbours apart allows.
  static const double radius = 64;
  static const double edgeMargin = 6;

  /// Gap between the main button and the first ring of items.
  static const double buttonGap = 8;

  /// Widest sweep: the full ring, used when the button has room all around.
  static const double maxSweep = 2 * math.pi;

  /// Sweeps tried in order: the full ring first, then narrower arcs near edges.
  static const List<double> _sweeps = <double>[
    maxSweep,
    270 * math.pi / 180,
    210 * math.pi / 180,
    150 * math.pi / 180,
    150 * math.pi / 180,
    120 * math.pi / 180,
    90 * math.pi / 180,
    60 * math.pi / 180,
  ];

  /// Neighbour gaps tried in order: the wheel look first, tighter only where a
  /// screen corner leaves no other way to keep every item on screen.
  static const List<double> _gaps = <double>[neighbourGap, 10, 4];

  /// Smallest radius that clears the main button and keeps neighbouring items
  /// [itemSize] + 2px apart when they are [step] radians apart.
  static double ringRadius({
    double step = 0,
    double itemSize = RadialMath.itemSize,
    double gap = neighbourGap,
  }) {
    final clear = buttonSize / 2 + itemSize / 2 + buttonGap;
    final s = math.sin(step / 2);
    final apart = s <= 1e-6 ? 0.0 : (itemSize + gap) / (2 * s);
    return math.max(clear, apart);
  }

  /// Where to fan the items from while the menu is open.
  ///
  /// A button parked against an edge leaves the arc no room, so the ring has to
  /// grow instead: six items against a wall sit ~139px out, against ~72px for a
  /// full ring. So while the tray is open the button steps inward just far
  /// enough for the full ring to fit, and goes back to [parked] on close. The
  /// parked position itself is never changed.
  ///
  /// Returns [parked] unchanged when it already has room, and on screens too
  /// small for the ring at all (there [itemLayout] narrows the arc as before).
  static Offset openCenter({
    required Offset parked,
    required Size screen,
    required EdgeInsets safe,
    required int count,
    double itemSize = RadialMath.itemSize,
  }) {
    if (count <= 0) return parked;
    // Room the full ring needs around the centre: its radius plus half an item.
    final need = ringRadius(step: 2 * math.pi / count, itemSize: itemSize) + itemSize / 2;
    final minX = safe.left + edgeMargin + need;
    final maxX = screen.width - safe.right - edgeMargin - need;
    final minY = safe.top + edgeMargin + need;
    final maxY = screen.height - safe.bottom - edgeMargin - need;
    // No room on an axis: leave that axis alone rather than push off screen.
    return Offset(
      minX > maxX ? parked.dx : parked.dx.clamp(minX, maxX),
      minY > maxY ? parked.dy : parked.dy.clamp(minY, maxY),
    );
  }

  /// Offsets (relative to the button center) of [count] items fanned on an arc
  /// that keeps every item fully inside [screen] minus [safe] padding.
  static List<Offset> itemOffsets({
    required Offset buttonCenter,
    required Size screen,
    required EdgeInsets safe,
    required int count,
    double itemSize = RadialMath.itemSize,
  }) => itemLayout(
    buttonCenter: buttonCenter,
    screen: screen,
    safe: safe,
    count: count,
    itemSize: itemSize,
  ).offsets;

  /// [itemOffsets] plus the arc they sit on (direction, sweep, radius), which the
  /// tray backing is drawn from.
  static RadialLayout itemLayout({
    required Offset buttonCenter,
    required Size screen,
    required EdgeInsets safe,
    required int count,
    double itemSize = RadialMath.itemSize,
  }) {
    if (count <= 0) return const RadialLayout(<Offset>[], 0, 0, 0);
    final bounds = Rect.fromLTRB(
      safe.left + edgeMargin,
      safe.top + edgeMargin,
      screen.width - safe.right - edgeMargin,
      screen.height - safe.bottom - edgeMargin,
    );
    final toCenter = (screen.center(Offset.zero) - buttonCenter);
    // Fan toward the side with the most room (the screen centre). Right in the
    // middle there is no best side: fan upward (the button is held from below).
    final ideal = toCenter.distance < 40 ? -math.pi / 2 : toCenter.direction;

    // 16 candidate directions, closest to "toward the screen center" first.
    final candidates = List<double>.generate(16, (i) => i * math.pi / 8)
      ..sort((a, b) => _angleDelta(a, ideal).compareTo(_angleDelta(b, ideal)));

    // The radius is the larger of "clears the button" and "neighbours do not
    // touch" for the arc's step: a wide fan stays tight, a narrow one (5 items in
    // a corner) grows only as much as it must.
    RadialLayout layout(double mid, double sweep, [double gap = neighbourGap]) {
      if (count == 1) {
        final r = ringRadius(itemSize: itemSize);
        return RadialLayout(<Offset>[Offset.fromDirection(mid, r)], mid, 0, r);
      }
      if (sweep >= 2 * math.pi - 1e-9) {
        // Full ring: even spacing all the way round.
        final step = 2 * math.pi / count;
        final r = ringRadius(step: step, itemSize: itemSize, gap: gap);
        return RadialLayout(
          <Offset>[for (var i = 0; i < count; i++) Offset.fromDirection(mid + step * i, r)],
          mid,
          sweep,
          r,
        );
      }
      final step = sweep / (count - 1);
      final r = ringRadius(step: step, itemSize: itemSize, gap: gap);
      return RadialLayout(
        <Offset>[
          for (var i = 0; i < count; i++) Offset.fromDirection(mid - sweep / 2 + step * i, r),
        ],
        mid,
        sweep,
        r,
      );
    }

    // Half a pixel of tolerance absorbs float noise for items sitting exactly
    // on an axis (e.g. 180 degrees) when the button hugs a corner.
    final tolerant = bounds.inflate(0.5);
    bool fits(RadialLayout l) => l.offsets.every((o) {
      final c = buttonCenter + o;
      return tolerant.contains(c - Offset(itemSize / 2, itemSize / 2)) &&
          tolerant.contains(c + Offset(itemSize / 2, itemSize / 2));
    });

    for (final gap in _gaps) {
      for (final sweep in _sweeps) {
        for (final mid in candidates) {
          final l = layout(mid, sweep, gap);
          if (fits(l)) return l;
        }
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
  }) => clampBox(topLeft: topLeft, screen: screen, safe: safe, box: Size.square(size));

  /// [clamp] for a box that is not square (the floating chips).
  static Offset clampBox({
    required Offset topLeft,
    required Size screen,
    required EdgeInsets safe,
    required Size box,
  }) {
    final minX = safe.left;
    final maxX = math.max(minX, screen.width - safe.right - box.width);
    final minY = safe.top;
    final maxY = math.max(minY, screen.height - safe.bottom - box.height);
    return Offset(topLeft.dx.clamp(minX, maxX), topLeft.dy.clamp(minY, maxY));
  }

  /// Item position while the tray swings open.
  ///
  /// [target] is the final offset from the button center, [radial] and [swing]
  /// are 0..1 (and may overshoot a little): the radius grows with [radial] while
  /// the angle sweeps in from [swingAngle] radians behind the target with
  /// [swing]. So each item travels along a spiral arc, never a straight line.
  static Offset swingOffset({
    required Offset target,
    required double radial,
    required double swing,
    double swingAngle = trayTurn,
  }) {
    final r = target.distance * radial;
    final a = target.direction - swingAngle * (1 - swing);
    return Offset(r * math.cos(a), r * math.sin(a));
  }

  /// How far (radians) the tray turns while opening: 75 degrees.
  static const double trayTurn = 75 * math.pi / 180;
}
