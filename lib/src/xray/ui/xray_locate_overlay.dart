import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/devtools.dart';
import '../../core/devtools_strings.dart';
import '../../overlay/draggable_float.dart';
import '../../core/devtools_theme.dart';
import '../xray_controller.dart';
import '../xray_models.dart';
import 'xray_colors.dart';
import 'xray_layer_labels.dart';

/// "Where is this widget?": dims the live app, pulses an outline around the
/// located widget and labels it, then fades away. Only the action bar takes
/// taps, so the app underneath stays usable. Drawn in the HUD, which sits above
/// dialogs, sheets and menus, so a widget inside one is highlighted on top.
class XrayLocateOverlay extends StatelessWidget {
  const XrayLocateOverlay({super.key, required this.controller, required this.fromPanel});

  final XrayController controller;

  /// Whether the Xray page is waiting underneath (the button says "Back to Xray"
  /// instead of "Close").
  final bool fromPanel;

  @override
  Widget build(BuildContext context) {
    final state = controller.locating;
    if (state == null) return const SizedBox.shrink();
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final safe = MediaQuery.paddingOf(context);
    final node = state.node;
    final id = node.primaryId;
    final picked = controller.isPicked(node);
    final bounds = state.bounds;

    final message = switch (state.status) {
      XrayLocateStatus.found => state.scrolled ? s.xrayLocateScrolled : null,
      XrayLocateStatus.offScreen => s.xrayLocateOffScreen,
      XrayLocateStatus.gone => s.xrayLocateGone,
      XrayLocateStatus.covered => s.xrayLocateCovered,
      XrayLocateStatus.scrolledOut => s.xrayLocateScrolledOut,
    };
    final failed = state.status != XrayLocateStatus.found;

    return Stack(
      key: const ValueKey<String>('devtools_xray_locate'),
      textDirection: TextDirection.ltr,
      children: [
        // Locate is a view-only mode: the app underneath takes no taps, scrolls
        // or drags, so the page cannot move out from under the highlight.
        const Positioned.fill(child: AbsorbPointer(child: SizedBox.expand())),
        if (bounds != null)
          Positioned.fill(
            child: IgnorePointer(
              child: _Highlight(
                key: ObjectKey(state),
                rect: bounds,
                color: XrayColors.of(t, node.idType),
                label:
                    '$id  ${node.widgetType}'
                    '${node.layer == XrayLayer.page ? '' : '  -  ${node.layer.label(s)}'}',
              ),
            ),
          ),
        LayoutBuilder(
          builder: (context, c) {
            final screen = c.biggest;
            final width = math.min(screen.width - 2 * t.spacing.md, 340.0);
            final scrollBtn = state.status == XrayLocateStatus.scrolledOut;
            // Roomy box; the bar itself hugs its content at the top of it.
            final box = Size(
              width,
              message == null ? 48 : 48 + 5.0 * 16 + 16 + (scrollBtn ? 48 : 0),
            );
            return Stack(
              textDirection: TextDirection.ltr,
              children: [
                DraggableFloat(
                  screen: screen,
                  safe: safe,
                  size: box,
                  position: Devtools.locateBarOffset,
                  onMoved: (p) => Devtools.locateBarOffset = p,
                  // Bottom centre above the gesture bar, never over the AppBar.
                  // If the located widget sits down there: just under the AppBar.
                  defaultPosition: (screen, safe, box) {
                    final x = (screen.width - box.width) / 2;
                    final bottomY = screen.height - safe.bottom - box.height - t.spacing.lg;
                    final hit = bounds != null && bounds.bottom > bottomY - t.spacing.sm;
                    return Offset(x, hit ? safe.top + kToolbarHeight + t.spacing.lg : bottomY);
                  },
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _LocateBar(
                      controller: controller,
                      node: node,
                      id: id,
                      picked: picked,
                      message: message,
                      failed: failed,
                      fromPanel: fromPanel,
                      canScroll: scrollBtn,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Slim, icon-led action bar: back, id, select, replay (+ status line and, for a
/// widget scrolled out of a lazy list, "Scroll to it"). Every button is 44x44.
class _LocateBar extends StatelessWidget {
  const _LocateBar({
    required this.controller,
    required this.node,
    required this.id,
    required this.picked,
    required this.message,
    required this.failed,
    required this.fromPanel,
    required this.canScroll,
  });

  final XrayController controller;
  final XrayNode node;
  final String id;
  final bool picked;
  final String? message;
  final bool failed;
  final bool fromPanel;
  final bool canScroll;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    Widget action(Key key, IconData icon, String tip, VoidCallback onTap, {Color? color}) =>
        SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            key: key,
            tooltip: tip,
            onPressed: onTap,
            iconSize: t.sizes.iconMd,
            color: color ?? t.textSecondary,
            padding: EdgeInsets.zero,
            icon: Icon(icon),
          ),
        );
    return Material(
      color: t.surfaceVariant,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radius.md),
        side: BorderSide(color: failed ? t.warning : t.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              action(
                const ValueKey<String>('devtools_xray_locate_back'),
                fromPanel ? Icons.arrow_back : Icons.close,
                fromPanel ? s.xrayLocateBack : s.close,
                controller.clearLocate,
                color: t.accent,
              ),
              Expanded(
                child: Text(
                  id,
                  key: const ValueKey<String>('devtools_xray_locate_id'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.code.copyWith(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              action(
                const ValueKey<String>('devtools_xray_locate_pick'),
                picked ? Icons.check_box : Icons.check_box_outline_blank,
                picked ? s.xrayLocateSelected : s.xrayLocateSelect,
                () => controller.togglePick(node),
                color: picked ? t.success : null,
              ),
              action(
                const ValueKey<String>('devtools_xray_locate_replay'),
                Icons.replay,
                s.xrayLocate,
                () => controller.locate(node),
              ),
            ],
          ),
          if (message != null)
            Padding(
              padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.sm),
              child: Text(
                message!,
                key: const ValueKey<String>('devtools_xray_locate_message'),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: t.label.copyWith(color: failed ? t.warning : t.textSecondary),
              ),
            ),
          if (canScroll)
            Padding(
              padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.xs),
              child: TextButton.icon(
                key: const ValueKey<String>('devtools_xray_locate_scroll'),
                onPressed: () => controller.scrollToAndLocate(node),
                icon: Icon(Icons.vertical_align_center, size: t.sizes.iconMd),
                label: Text(s.xrayLocateScrollTo),
              ),
            ),
        ],
      ),
    );
  }
}

class _Highlight extends StatefulWidget {
  const _Highlight({super.key, required this.rect, required this.color, required this.label});

  final Rect rect;
  final Color color;
  final String label;

  @override
  State<_Highlight> createState() => _HighlightState();
}

class _HighlightState extends State<_Highlight> with TickerProviderStateMixin {
  // Two motions. The entry runs once: it fades the overlay in and eases the
  // pulse down from "look here" to a calm amplitude. The beat then keeps
  // breathing for as long as the overlay is up, so the outline stays findable
  // on a busy screen instead of freezing into part of the picture.
  static const Duration _entry = Duration(milliseconds: 1200);
  static const Duration _beat = Duration(milliseconds: 1600);
  late final AnimationController _c = AnimationController(vsync: this, duration: _entry)..forward();
  late final AnimationController _b = AnimationController(vsync: this, duration: _beat)..repeat();

  @override
  void dispose() {
    _c.dispose();
    _b.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final size = MediaQuery.sizeOf(context);
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_c, _b]),
      builder: (context, _) {
        final v = _c.value;
        final appear = (v / 0.2).clamp(0.0, 1.0);
        // The wave never stops; only how far it swings settles down, so the
        // outline keeps moving without being loud about it.
        final wave = 0.5 + 0.5 * math.sin(_b.value * math.pi * 2);
        final amplitude = 1 - 0.5 * Curves.easeOut.transform(v);
        final pulse = 0.3 + 0.7 * amplitude * wave;
        final target = widget.rect.inflate(2 + 3 * pulse);
        final labelAbove = target.top > 90;
        return Opacity(
          opacity: appear,
          child: Stack(
            textDirection: TextDirection.ltr,
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _DimPainter(
                    hole: target,
                    dim: t.scrim.withValues(alpha: 0.62),
                    ring: widget.color,
                    ringWidth: 3 + 2 * pulse,
                    radius: t.radius.sm,
                  ),
                ),
              ),
              Positioned(
                left: target.left.clamp(4.0, math.max(4.0, size.width - 4)),
                top: labelAbove ? null : target.bottom + 4,
                bottom: labelAbove ? size.height - target.top + 4 : null,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: math.max(120, size.width - 24)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.color,
                      borderRadius: BorderRadius.circular(t.radius.sm),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: t.spacing.sm, vertical: 2),
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.code.copyWith(
                          color: t.onSolid,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DimPainter extends CustomPainter {
  const _DimPainter({
    required this.hole,
    required this.dim,
    required this.ring,
    required this.ringWidth,
    required this.radius,
  });

  final Rect hole;
  final Color dim;
  final Color ring;
  final double ringWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(hole, Radius.circular(radius));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rr);
    canvas.drawPath(path, Paint()..color = dim);
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ringWidth
        ..color = ring,
    );
  }

  @override
  bool shouldRepaint(_DimPainter old) =>
      hole != old.hole || ringWidth != old.ringWidth || dim != old.dim || ring != old.ring;
}
