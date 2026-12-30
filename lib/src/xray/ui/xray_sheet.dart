import 'package:flutter/material.dart';

import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../xray_models.dart';
import 'xray_colors.dart';

/// Detail card for a tapped badge, with 1-tap copy.
class XraySheet extends StatelessWidget {
  const XraySheet({
    super.key,
    required this.node,
    required this.onCopy,
    required this.onClose,
    this.picked = false,
    this.pickCount = 0,
    this.onTogglePick,
    this.onLocate,
  });

  /// Whether [node] is selected for generation.
  final bool picked;

  /// Total widgets selected for generation (shown as "3 selected").
  final int pickCount;

  /// Select / unselect [node]; the button is hidden when null.
  final VoidCallback? onTogglePick;

  /// Highlight [node] on the live app; the button is hidden when null.
  final VoidCallback? onLocate;

  final XrayNode node;
  final ValueChanged<String> onCopy;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final color = XrayColors.of(t, node.idType);
    Widget row(String k, String v, {bool mono = false}) =>
        DevtoolsKeyValueRow(label: k, value: v, labelWidth: 90, mono: mono);
    return Material(
      key: const ValueKey<String>('devtools_xray_sheet'),
      elevation: 12,
      color: t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(t.radius.lg)),
        side: BorderSide(color: t.border),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(t.spacing.lg, t.spacing.md, t.spacing.sm, t.spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DevtoolsPill(text: node.badgePrefix, color: color, solid: true, fontSize: 12),
                const Spacer(),
                DevtoolsIconButton(tooltip: s.close, onPressed: onClose, icon: Icons.close),
              ],
            ),
            SizedBox(height: t.spacing.xs),
            SelectableText(
              node.primaryId,
              style: t.code.copyWith(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (!node.hasId)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.spacing.xs),
                child: Text(s.xrayNoId, style: t.label.copyWith(color: color)),
              ),
            SizedBox(height: t.spacing.sm),
            row(s.xrayWidget, node.widgetType),
            row(s.xrayScreen, node.screenName),
            if (node.label != null) row(s.xrayLabel, node.label!),
            if (node.hasSemantics) row('Semantics', node.semanticsId!, mono: true),
            if (node.hasKey) row('ValueKey', node.keyId!, mono: true),
            if (!node.hasId) row(s.xraySuggested, node.suggestedId, mono: true),
            row(
              s.xraySource,
              node.hasSource
                  ? '${_shortFile(node.sourceFile!)}:${node.sourceLine}:${node.sourceColumn}'
                  : s.xraySourceUnknown,
              mono: node.hasSource,
            ),
            row(
              s.xrayBounds,
              '${node.bounds.left.round()}, ${node.bounds.top.round()}  ${node.bounds.width.round()}x${node.bounds.height.round()}',
            ),
            SizedBox(height: t.spacing.sm),
            FilledButton.icon(
              key: const ValueKey<String>('devtools_xray_copy'),
              onPressed: () => onCopy(node.primaryId),
              icon: Icon(Icons.copy, size: t.sizes.iconMd),
              label: Text(s.xrayCopyId),
            ),
            if (onLocate != null) ...[
              SizedBox(height: t.spacing.xs),
              OutlinedButton.icon(
                key: const ValueKey<String>('devtools_xray_sheet_locate'),
                onPressed: onLocate,
                icon: Icon(Icons.my_location, size: t.sizes.iconMd),
                label: Text(s.xrayLocate),
              ),
            ],
            if (onTogglePick != null) ...[
              SizedBox(height: t.spacing.xs),
              OutlinedButton.icon(
                key: const ValueKey<String>('devtools_xray_pick'),
                onPressed: onTogglePick,
                icon: Icon(
                  picked ? Icons.check_box : Icons.check_box_outline_blank,
                  size: t.sizes.iconMd,
                ),
                label: Text(
                  picked
                      ? '${s.xrayUnselect}  (${s.xraySelectedCount(pickCount)})'
                      : pickCount > 0
                      ? '${s.xraySelectForGeneration}  (${s.xraySelectedCount(pickCount)})'
                      : s.xraySelectForGeneration,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _shortFile(String file) {
  final path = file.startsWith('file://') ? Uri.tryParse(file)?.path ?? file : file;
  final parts = path.split('/');
  return parts.length <= 3 ? path : parts.sublist(parts.length - 3).join('/');
}
