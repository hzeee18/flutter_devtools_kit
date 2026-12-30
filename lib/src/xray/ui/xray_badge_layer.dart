import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/devtools_theme.dart';
import '../xray_controller.dart';
import '../xray_models.dart';
import 'xray_colors.dart';

/// On-screen outlines and ID badges. Only the badges take taps; the outlines
/// ignore pointers so the app underneath stays usable.
class XrayBadgeLayer extends StatelessWidget {
  const XrayBadgeLayer({super.key, required this.controller});

  final XrayController controller;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final nodes = controller.result.onScreenNodes;
    // Everything is drawn inside the part of the widget that is really visible
    // (scroll viewport, app bars and system bars already cut away by the scan),
    // so nothing floats over an AppBar or the status bar. Widgets behind an open
    // dialog / sheet / menu are not drawn at all.
    return ClipRect(
      child: Stack(
        textDirection: TextDirection.ltr,
        clipBehavior: Clip.none,
        children: [for (final n in nodes) ..._draw(t, n)],
      ),
    );
  }

  List<Widget> _draw(DevtoolsTheme t, XrayNode n) {
    final v = n.visibleBounds ?? n.bounds;
    final strong = controller.selected?.uid == n.uid || controller.isPicked(n);
    final color = XrayColors.of(t, n.idType).withValues(alpha: strong ? 1 : 0.7);
    final width = strong ? 2.5 : 1.2;
    const tol = 0.5;
    // An edge that was cut by a clip is not the widget's edge: do not outline it.
    BorderSide edge(bool cut) => cut ? BorderSide.none : BorderSide(color: color, width: width);
    return [
      Positioned.fromRect(
        rect: v,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                left: edge(v.left > n.bounds.left + tol),
                top: edge(v.top > n.bounds.top + tol),
                right: edge(v.right < n.bounds.right - tol),
                bottom: edge(v.bottom < n.bounds.bottom - tol),
              ),
            ),
          ),
        ),
      ),
      // The label stays inside the visible part.
      Positioned(
        left: v.left,
        top: v.top,
        width: math.min(_Badge.maxWidth, v.width),
        height: math.min(_Badge.height, v.height),
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 0,
            maxWidth: math.min(_Badge.maxWidth, v.width),
            minHeight: 0,
            maxHeight: _Badge.height * 3,
            child: Align(
              alignment: Alignment.topLeft,
              child: _Badge(
                key: ValueKey<String>('devtools_xray_badge_${n.uid}'),
                node: n,
                picked: controller.isPicked(n),
                onTap: () => controller.select(n),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

class _Badge extends StatelessWidget {
  const _Badge({super.key, required this.node, required this.onTap, this.picked = false});

  /// Widest a label gets, and the height reserved for its single line.
  static const double maxWidth = 170;
  static const double height = 14;

  final XrayNode node;
  final VoidCallback onTap;
  final bool picked;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final color = XrayColors.of(t, node.idType);
    final base = node.hasId ? '${node.badgePrefix} ${node.primaryId}' : node.badgePrefix;
    final text = picked ? '\u2713 $base' : base;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        padding: EdgeInsets.symmetric(horizontal: t.spacing.xs, vertical: 1),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.only(bottomRight: Radius.circular(t.radius.sm)),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.code.copyWith(
            color: t.onSolid,
            fontSize: 9,
            height: 1.2,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
