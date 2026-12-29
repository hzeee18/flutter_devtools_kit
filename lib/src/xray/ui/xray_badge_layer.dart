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
    final nodes = controller.result.nodes;
    return Stack(
      textDirection: TextDirection.ltr,
      clipBehavior: Clip.none,
      children: [
        for (final n in nodes) ...[
          Positioned.fromRect(
            rect: n.bounds,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: XrayColors.of(
                      t,
                      n.idType,
                    ).withValues(alpha: controller.selected?.uid == n.uid ? 1 : 0.7),
                    width: controller.selected?.uid == n.uid ? 2.5 : 1.2,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: n.bounds.left,
            top: n.bounds.top,
            child: _Badge(node: n, onTap: () => controller.select(n)),
          ),
        ],
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.node, required this.onTap});

  final XrayNode node;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final color = XrayColors.of(t, node.idType);
    final text = node.hasId ? '${node.badgePrefix} ${node.primaryId}' : node.badgePrefix;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 170),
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
