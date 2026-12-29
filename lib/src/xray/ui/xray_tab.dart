import 'package:flutter/material.dart';

import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../xray_controller.dart';
import '../xray_models.dart';
import 'xray_colors.dart';

/// Xray tool screen: badge toggle, counters, filter, search, inventory.
class XrayTab extends StatefulWidget {
  const XrayTab({super.key, required this.controller});

  final XrayController controller;

  @override
  State<XrayTab> createState() => _XrayTabState();
}

class _XrayTabState extends State<XrayTab> {
  @override
  void initState() {
    super.initState();
    // Populate the inventory when the tool opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.rescan();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final result = c.result;
        final nodes = c.visibleNodes;
        return Column(
          children: [
            DevtoolsSwitchRow(
              key: const ValueKey<String>('devtools_xray_badges_switch'),
              value: c.showBadges,
              onChanged: c.setShowBadges,
              title: s.xrayShowBadges,
              subtitle: s.xrayShowBadgesHint,
            ),
            const DevtoolsDivider(),
            DevtoolsToolbar(
              children: [
                Row(
                  children: [
                    _Stat(label: s.xrayTotal, value: result.total, color: t.textSecondary),
                    _Stat(
                      label: s.xrayHasId,
                      value: result.hasIdCount,
                      color: XrayColors.of(t, XrayIdType.semantics),
                    ),
                    _Stat(
                      label: s.xrayMissingId,
                      value: result.missingCount,
                      color: XrayColors.of(t, XrayIdType.missing),
                    ),
                    const Spacer(),
                    DevtoolsIconButton(
                      tooltip: s.xrayRescan,
                      icon: Icons.refresh,
                      onPressed: c.rescan,
                    ),
                  ],
                ),
                DevtoolsSearchField(
                  key: const ValueKey<String>('devtools_xray_search'),
                  hint: s.xraySearchHint,
                  onChanged: c.setQuery,
                ),
                Row(
                  children: [
                    for (final (filter, label) in <(XrayFilter, String)>[
                      (XrayFilter.all, s.all),
                      (XrayFilter.hasId, s.xrayHasId),
                      (XrayFilter.missingId, s.xrayMissingId),
                    ])
                      Padding(
                        padding: EdgeInsets.only(right: t.spacing.sm),
                        child: DevtoolsFilterChip(
                          label: label,
                          selected: c.filter == filter,
                          onSelected: (_) => c.setFilter(filter),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            Expanded(
              child: nodes.isEmpty
                  ? DevtoolsEmptyState(
                      message: s.xrayEmpty,
                      icon: Icons.center_focus_strong_outlined,
                    )
                  : ListView.separated(
                      itemCount: nodes.length,
                      separatorBuilder: (_, _) => const DevtoolsDivider(),
                      itemBuilder: (context, i) => _NodeTile(node: nodes[i], controller: c),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(right: t.spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$value',
            style: t.title.copyWith(color: color, fontWeight: FontWeight.w800, fontSize: 18),
          ),
          Text(label, style: t.label.copyWith(color: t.textMuted)),
        ],
      ),
    );
  }
}

class _NodeTile extends StatelessWidget {
  const _NodeTile({required this.node, required this.controller});

  final XrayNode node;
  final XrayController controller;

  Future<void> _copy(BuildContext context, DevtoolsStrings s, String id) async {
    await controller.copyId(id);
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.xrayCopiedToast(id)),
          duration: const Duration(milliseconds: 1200),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final color = XrayColors.of(t, node.idType);
    final id = node.hasId ? node.primaryId : node.suggestedId;
    return DevtoolsListRow(
      leading: DevtoolsPill(text: node.badgePrefix, color: color, solid: true, fontSize: 10),
      trailing: DevtoolsIconButton(
        tooltip: s.xrayCopyId,
        icon: Icons.copy,
        onPressed: () => _copy(context, s, id),
      ),
      // Tapping a row copies its id in one tap.
      onTap: () => _copy(context, s, id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            id,
            style: t.code.copyWith(
              fontSize: 13,
              fontStyle: node.hasId ? FontStyle.normal : FontStyle.italic,
            ),
          ),
          Text(
            '${node.widgetType}${node.label != null ? '  -  ${node.label}' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.label.copyWith(color: t.textMuted),
          ),
        ],
      ),
    );
  }
}
