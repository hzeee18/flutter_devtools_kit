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

  /// Small red counter on the icon (0 hides it).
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
    this.mainBadgeCount = 0,
    this.mainActive = false,
    this.mainIcon = Icons.bug_report_rounded,
    this.animationDuration = const Duration(milliseconds: 240),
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
  final int mainBadgeCount;

  /// Shows an accent ring + green dot on the main button (a tool is on).
  final bool mainActive;
  final IconData mainIcon;
  final Duration animationDuration;
  final ValueChanged<bool>? onExpandedChanged;

  @override
  State<RadialMenu> createState() => RadialMenuState();
}

class RadialMenuState extends State<RadialMenu> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Offset _position;
  bool _dragging = false;

  bool get isExpanded =>
      _controller.status == AnimationStatus.forward ||
      _controller.status == AnimationStatus.completed;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.animationDuration);
    _position = RadialMath.clamp(
      topLeft: widget.initialPosition,
      screen: widget.screenSize,
      safe: widget.safePadding,
    );
  }

  @override
  void didUpdateWidget(RadialMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.screenSize != widget.screenSize || oldWidget.safePadding != widget.safePadding) {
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

  void _onPanStart(DragStartDetails d) {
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
    final center = _position + const Offset(size / 2, size / 2);
    final offsets = RadialMath.itemOffsets(
      buttonCenter: center,
      screen: widget.screenSize,
      safe: widget.safePadding,
      count: widget.items.length,
    );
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
                builder: (_, _) =>
                    ColoredBox(color: t.scrim.withValues(alpha: t.scrim.a * _controller.value)),
              ),
            ),
          ),
        // Items fan out from the button center.
        for (var i = 0; i < widget.items.length; i++)
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _stagger(i, widget.items.length, _controller.value);
              if (t <= 0) return const SizedBox.shrink();
              final o = offsets[i] * t;
              final half = RadialMath.itemSize / 2;
              return Positioned(
                left: center.dx + o.dx - half,
                top: center.dy + o.dy - half,
                child: Opacity(
                  opacity: t.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: 0.4 + 0.6 * t.clamp(0.0, 1.0),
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
                  ),
                ),
              );
            },
          ),
        // Main button.
        Positioned(
          left: _position.dx,
          top: _position.dy,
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
                              isExpanded && _controller.value > 0.5 ? Icons.close : widget.mainIcon,
                              color: t.onAccent,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.mainActive)
                      const Positioned(
                        left: 0,
                        top: 0,
                        child: _ActiveDot(key: ValueKey<String>('devtools_main_active_dot')),
                      ),
                    if (widget.mainBadgeCount > 0 && !isExpanded)
                      Positioned(
                        right: -2,
                        top: -2,
                        child: _CountBadge(count: widget.mainBadgeCount),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Staggered progress for item [i]: later items start slightly later.
  static double _stagger(int i, int n, double t) {
    final start = n <= 1 ? 0.0 : (i / n) * 0.45;
    final span = 1 - 0.45 + (n <= 1 ? 0.45 : 0);
    final local = ((t - start) / span).clamp(0.0, 1.0);
    return Curves.easeOutBack.transform(local);
  }
}

class _ItemButton extends StatelessWidget {
  const _ItemButton({required this.item, required this.onTapped, this.onLongPressed});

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
              shape: CircleBorder(side: BorderSide(color: item.active ? t.success : t.border)),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTapped,
                onLongPress: onLongPressed,
                child: SizedBox(
                  width: RadialMath.itemSize,
                  height: RadialMath.itemSize,
                  child: Icon(item.icon, color: fg, size: t.sizes.iconLg),
                ),
              ),
            ),
            if (item.badgeCount > 0)
              Positioned(right: -4, top: -4, child: _CountBadge(count: item.badgeCount)),
            if (item.active)
              const Positioned(
                right: -1,
                top: -1,
                child: _ActiveDot(key: ValueKey<String>('devtools_item_active_dot')),
              ),
          ],
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: EdgeInsets.symmetric(horizontal: t.spacing.xs),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: t.error,
        borderRadius: BorderRadius.circular(t.radius.pill),
        border: Border.all(color: t.background, width: 1.5),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: t.label.copyWith(
          color: t.onSolid,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          height: 1.2,
        ),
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
