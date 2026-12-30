import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/devtools_theme.dart';
import 'radial_math.dart';

/// One entry of the radial menu.
class RadialMenuItem {
  const RadialMenuItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPress,
    this.badgeCount = 0,
    this.active = false,
  });

  final String id;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Shows a small red dot on the icon when > 0 (0 hides it). The number
  /// itself is not displayed.
  final int badgeCount;

  /// Highlights the icon (e.g. Xray badges are on).
  final bool active;
}

/// Draggable round button that fans [items] out on an arc when tapped.
///
/// Place it in a [Stack] that fills the screen. The arc direction adapts to
/// the button position so items never leave the visible area.
class RadialMenu extends StatefulWidget {
  const RadialMenu({
    super.key,
    required this.items,
    required this.screenSize,
    required this.safePadding,
    required this.initialPosition,
    required this.onPositionChanged,
    required this.openLabel,
    required this.closeLabel,
    this.mainActive = false,
    this.mainIcon = Icons.bug_report_rounded,
    this.animationDuration = const Duration(milliseconds: 320),
    this.onExpandedChanged,
  });

  final List<RadialMenuItem> items;
  final Size screenSize;
  final EdgeInsets safePadding;

  /// Top-left of the main button.
  final Offset initialPosition;
  final ValueChanged<Offset> onPositionChanged;
  final String openLabel;
  final String closeLabel;

  /// Shows an accent ring + green dot on the main button (a tool is on).
  final bool mainActive;
  final IconData mainIcon;

  /// Time to swing open; closing takes 70% of it.
  final Duration animationDuration;
  final ValueChanged<bool>? onExpandedChanged;

  @override
  State<RadialMenu> createState() => RadialMenuState();
}

class RadialMenuState extends State<RadialMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Offset _position;
  bool _dragging = false;

  bool get isExpanded =>
      _controller.status == AnimationStatus.forward ||
      _controller.status == AnimationStatus.completed;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
      reverseDuration: widget.animationDuration * 0.7,
    );
    _position = RadialMath.clamp(
      topLeft: widget.initialPosition,
      screen: widget.screenSize,
      safe: widget.safePadding,
    );
  }

  @override
  void didUpdateWidget(RadialMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.screenSize != widget.screenSize ||
        oldWidget.safePadding != widget.safePadding) {
      _position = RadialMath.clamp(
        topLeft: _position,
        screen: widget.screenSize,
        safe: widget.safePadding,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void expand() {
    if (isExpanded) return;
    _controller.forward();
    widget.onExpandedChanged?.call(true);
    setState(() {});
  }

  void collapse() {
    if (!isExpanded) return;
    _controller.reverse();
    widget.onExpandedChanged?.call(false);
    setState(() {});
  }

  void toggle() => isExpanded ? collapse() : expand();

  /// Centre the tray fans from for a button parked at [parkedCenter].
  Offset _openCenterFor(Offset parkedCenter) => RadialMath.openCenter(
    parked: parkedCenter,
    screen: widget.screenSize,
    safe: widget.safePadding,
    count: widget.items.length,
  );

  /// How far the button is currently drawn from its parked spot (0 when closed).
  Offset get _openShift {
    final v = Curves.easeOutCubic.transform(_controller.value.clamp(0.0, 1.0));
    if (v <= 0) return Offset.zero;
    const half = Offset(RadialMath.buttonSize / 2, RadialMath.buttonSize / 2);
    final parked = _position + half;
    return (_openCenterFor(parked) - parked) * v;
  }

  void _onPanStart(DragStartDetails d) {
    // Grabbed while the tray is open: the button is drawn inward of its parked
    // spot, and collapsing would undo that. Adopt where it is actually drawn as
    // its position first, so it does not jump out from under the finger.
    final shift = _openShift;
    if (shift != Offset.zero) {
      _position = RadialMath.clamp(
        topLeft: _position + shift,
        screen: widget.screenSize,
        safe: widget.safePadding,
      );
    }
    collapse(); // dragging always collapses first
    setState(() => _dragging = true);
  }

  void _onPanUpdate(DragUpdateDetails d) {
    setState(() {
      _position = RadialMath.clamp(
        topLeft: _position + d.delta,
        screen: widget.screenSize,
        safe: widget.safePadding,
      );
    });
  }

  void _onPanEnd(DragEndDetails d) {
    // Free placement: the button stays exactly where it was dropped.
    setState(() => _dragging = false);
    widget.onPositionChanged(_position);
  }

  @override
  Widget build(BuildContext context) {
    const size = RadialMath.buttonSize;
    final parkedCenter = _position + const Offset(size / 2, size / 2);
    // Against a wall the arc has no room and the ring grows instead, so while
    // the tray is open the button steps inward far enough for the full ring and
    // slides back on close. `_position` (what gets saved) never changes.
    final openCenter = _openCenterFor(parkedCenter);
    final layout = RadialMath.itemLayout(
      buttonCenter: openCenter,
      screen: widget.screenSize,
      safe: widget.safePadding,
      count: widget.items.length,
    );
    final offsets = layout.offsets;
    // Items leave a button that is itself moving: both read the same progress,
    // so the motion stays continuous when the tray is reversed mid-swing.
    Offset centerAt(double v) => Offset.lerp(
      parkedCenter,
      openCenter,
      Curves.easeOutCubic.transform(v.clamp(0.0, 1.0)),
    )!;
    final t = DevtoolsTheme.of(context);

    return Stack(
      textDirection: TextDirection.ltr,
      clipBehavior: Clip.none,
      children: [
        // Tap outside collapses.
        if (isExpanded)
          Positioned.fill(
            child: GestureDetector(
              key: const ValueKey<String>('devtools_radial_scrim'),
              behavior: HitTestBehavior.opaque,
              onTap: collapse,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (_, _) => ColoredBox(
                  color: t.scrim.withValues(
                    alpha: t.scrim.a * _controller.value,
                  ),
                ),
              ),
            ),
          ),
        // The tray swings open: items leave the button along a spiral arc (radius
        // and angle both interpolate), overshoot their slot a hair and settle.
        // Everything is a function of the controller value, so reversing in the
        // middle of the motion is continuous. The item widget is built once
        // and passed as the builder child.
        for (var i = 0; i < widget.items.length; i++)
          AnimatedBuilder(
            animation: _controller,
            child: _ItemButton(
              item: widget.items[i],
              onTapped: () {
                collapse();
                widget.items[i].onTap();
              },
              onLongPressed: widget.items[i].onLongPress == null
                  ? null
                  : () {
                      collapse();
                      widget.items[i].onLongPress!();
                    },
            ),
            builder: (context, child) {
              final p = _stagger(i, widget.items.length, _controller.value);
              if (p <= 0) return const SizedBox.shrink();
              final swing = _detent.transform(p);
              final o = RadialMath.swingOffset(
                target: offsets[i],
                radial: Curves.easeOutCubic.transform(p),
                swing: swing,
              );
              final half = RadialMath.itemSize / 2;
              final center = centerAt(_controller.value);
              // The tray turns by `turn`; the glyph counter-rotates to stay
              // (nearly) upright, so it tilts only a few degrees while swinging.
              final turn = RadialMath.trayTurn * (1 - swing);
              return Positioned(
                left: center.dx + o.dx - half,
                top: center.dy + o.dy - half,
                child: Opacity(
                  opacity: p.clamp(0.0, 1.0),
                  child: Transform.rotate(
                    angle: turn * 0.15,
                    child: Transform.scale(
                      scale: 0.4 + 0.6 * p.clamp(0.0, 1.0),
                      child: child,
                    ),
                  ),
                ),
              );
            },
          ),
        // Main button.
        Positioned(
          left: _position.dx,
          top: _position.dy,
          child: AnimatedBuilder(
            animation: _controller,
            // Transform moves the hit area with the glyph, so the button stays
            // draggable while the tray is open.
            builder: (context, child) => Transform.translate(
              offset: centerAt(_controller.value) - parkedCenter,
              child: child,
            ),
            child: GestureDetector(
              onPanStart: _onPanStart,
              onPanUpdate: _onPanUpdate,
              onPanEnd: _onPanEnd,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => Semantics(
                  button: true,
                  label: isExpanded ? widget.closeLabel : widget.openLabel,
                  child: Stack(
                    clipBehavior: Clip.none,
                    textDirection: TextDirection.ltr,
                    children: [
                      Material(
                        key: const ValueKey<String>('devtools_radial_main'),
                        color: t.accent,
                        shape: CircleBorder(
                          side: widget.mainActive
                              ? BorderSide(color: t.success, width: 3)
                              : BorderSide.none,
                        ),
                        elevation: _dragging ? 10 : 6,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: toggle,
                          child: SizedBox(
                            width: size,
                            height: size,
                            child: Transform.rotate(
                              angle: _controller.value * math.pi / 2,
                              child: Icon(
                                isExpanded && _controller.value > 0.5
                                    ? Icons.close
                                    : widget.mainIcon,
                                color: t.onAccent,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // One dot only: green when a tool is active. Alerts stay on
                      // the tool's own icon inside the menu.
                      if (widget.mainActive)
                        const Positioned(
                          right: 0,
                          top: 0,
                          child: _ActiveDot(
                            key: ValueKey<String>('devtools_main_active_dot'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Mechanical detent: a short fast sweep that overshoots its slot by ~3% and
  /// settles. Same curve both ways, so closing folds back along the same path.
  static const Curve _detent = Cubic(0.22, 0.9, 0.32, 1.1);

  /// Staggered progress for item [i]: the first item leads, the rest follow. The
  /// last item finishes exactly when the controller does. Reversing the controller
  /// reverses the order (the last item folds first).
  static double _stagger(int i, int n, double t) {
    const lag = 0.45;
    final start = n <= 1 ? 0.0 : (i / n) * lag;
    final lastStart = n <= 1 ? 0.0 : ((n - 1) / n) * lag;
    final span = 1 - lastStart;
    return ((t - start) / span).clamp(0.0, 1.0);
  }
}

class _ItemButton extends StatelessWidget {
  const _ItemButton({
    required this.item,
    required this.onTapped,
    this.onLongPressed,
  });

  final RadialMenuItem item;
  final VoidCallback onTapped;
  final VoidCallback? onLongPressed;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final fg = item.active ? t.success : t.textPrimary;
    return Tooltip(
      message: item.label,
      child: Semantics(
        button: true,
        label: item.label,
        child: Stack(
          clipBehavior: Clip.none,
          textDirection: TextDirection.ltr,
          children: [
            Material(
              key: ValueKey<String>('devtools_radial_item_${item.id}'),
              color: t.surfaceVariant,
              shape: CircleBorder(
                side: BorderSide(color: item.active ? t.success : t.border),
              ),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTapped,
                onLongPress: onLongPressed,
                child: SizedBox(
                  width: RadialMath.itemSize,
                  height: RadialMath.itemSize,
                  child: Icon(
                    item.icon,
                    color: fg,
                    size: RadialMath.itemSize * 0.5,
                  ),
                ),
              ),
            ),
            if (item.badgeCount > 0)
              Positioned(
                right: -2,
                top: -2,
                child: _AlertDot(
                  key: ValueKey<String>('devtools_error_dot_${item.id}'),
                  ringColor: t.surfaceVariant,
                ),
              ),
            // The green "on" dot normally sits top-right; when the red dot is
            // there too it moves to the bottom-right so both stay readable.
            if (item.active)
              Positioned(
                right: -1,
                top: item.badgeCount > 0 ? null : -1,
                bottom: item.badgeCount > 0 ? -1 : null,
                child: const _ActiveDot(
                  key: ValueKey<String>('devtools_item_active_dot'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Small solid red dot: "something needs a look" (failed requests). No number.
/// The thin ring uses the color of the button it sits on.
class _AlertDot extends StatelessWidget {
  const _AlertDot({super.key, required this.ringColor});

  final Color ringColor;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: t.error,
        shape: BoxShape.circle,
        border: Border.all(color: ringColor, width: 1.5),
      ),
    );
  }
}

/// Small green "on" dot.
class _ActiveDot extends StatelessWidget {
  const _ActiveDot({super.key});

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: t.success,
        shape: BoxShape.circle,
        border: Border.all(color: t.background, width: 1.5),
      ),
    );
  }
}
