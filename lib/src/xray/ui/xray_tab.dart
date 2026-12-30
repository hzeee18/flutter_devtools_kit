import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../core/devtools_config.dart' show DevtoolsShareHandler;
import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../xray_controller.dart';
import '../xray_models.dart';
import 'xray_colors.dart';
import 'xray_editors.dart';
import 'xray_layer_labels.dart';

/// Saves the exported selection JSON next to the log files; null on failure.
typedef XraySelectionSaver = Future<File?> Function(String json);

/// Xray tool screen: badge toggle, counters, filter, search, inventory, and the
/// "select for generation" flow (checkbox per row, export bar).
class XrayTab extends StatefulWidget {
  const XrayTab({super.key, required this.controller, this.onShare, this.saveSelection});

  final XrayController controller;

  /// `DevtoolsConfig.onShare`; the Share action is hidden when null.
  final DevtoolsShareHandler? onShare;

  /// Writes the export to a file; the Save action is hidden when null.
  final XraySelectionSaver? saveSelection;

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
            DevtoolsSwitchRow(
              key: const ValueKey<String>('devtools_xray_all_widgets_switch'),
              value: c.showAllWidgets,
              onChanged: c.setShowAllWidgets,
              title: s.xrayShowAllWidgets,
              subtitle: s.xrayShowAllWidgetsHint,
            ),
            const DevtoolsDivider(),
            _NamingRow(controller: c),
            const DevtoolsDivider(),
            if (c.pickCount > 0) ...[
              _SelectionBar(
                controller: c,
                onShare: widget.onShare,
                saveSelection: widget.saveSelection,
              ),
              const DevtoolsDivider(),
            ],
            DevtoolsToolbar(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DevtoolsSearchField(
                        key: const ValueKey<String>('devtools_xray_search'),
                        hint: s.xraySearchHint,
                        onChanged: c.setQuery,
                      ),
                    ),
                    SizedBox(width: t.spacing.xs),
                    DevtoolsIconButton(
                      tooltip: s.xrayRescan,
                      icon: Icons.refresh,
                      onPressed: c.rescan,
                    ),
                  ],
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
                  : _Inventory(nodes: nodes, controller: c),
            ),
          ],
        );
      },
    );
  }
}

/// "Naming: {screen}_{widget}_{label}" with an edit action.
class _NamingRow extends StatelessWidget {
  const _NamingRow({required this.controller});

  final XrayController controller;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return DevtoolsListRow(
      key: const ValueKey<String>('devtools_xray_naming_row'),
      onTap: () => showXrayNamingDialog(context, controller: controller),
      trailing: DevtoolsIconButton(
        key: const ValueKey<String>('devtools_xray_naming_edit'),
        tooltip: s.xrayNamingTitle,
        icon: Icons.edit_outlined,
        onPressed: () => showXrayNamingDialog(context, controller: controller),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.xrayNaming, style: t.label.copyWith(color: t.textMuted)),
          Text(
            controller.namingTemplate,
            key: const ValueKey<String>('devtools_xray_naming_value'),
            style: t.code.copyWith(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// The inventory list, with a header whenever the surface changes (page, dialog,
/// sheet, menu, ... and "behind the open dialog").
class _Inventory extends StatelessWidget {
  const _Inventory({required this.nodes, required this.controller});

  final List<XrayNode> nodes;
  final XrayController controller;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final grouped = nodes.any((n) => n.covered || n.layer != XrayLayer.page);
    final rows = <Object>[];
    String? last;
    for (final n in nodes) {
      final g = xrayGroupLabel(s, n);
      if (grouped && g != last) rows.add(g);
      last = g;
      rows.add(n);
    }
    return ListView.separated(
      itemCount: rows.length,
      separatorBuilder: (_, _) => const DevtoolsDivider(),
      itemBuilder: (context, i) {
        final r = rows[i];
        if (r is XrayNode) return _NodeTile(node: r, controller: controller);
        return Padding(
          key: ValueKey<String>('devtools_xray_group_$r'),
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md),
          child: DevtoolsSectionHeader(title: r as String),
        );
      },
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
    final id = node.primaryId;
    final picked = controller.isPicked(node);
    return DevtoolsListRow(
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 28,
            height: 28,
            child: Checkbox(
              key: ValueKey<String>('devtools_xray_pick_${node.uid}'),
              value: picked,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              semanticLabel: s.xraySelectRow,
              onChanged: (_) => controller.togglePick(node),
            ),
          ),
          SizedBox(width: t.spacing.xs),
          DevtoolsPill(text: node.badgePrefix, color: color, solid: true, fontSize: 10),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DevtoolsIconButton(
            key: ValueKey<String>('devtools_xray_locate_${node.uid}'),
            tooltip: s.xrayLocate,
            icon: Icons.my_location,
            onPressed: () => controller.locate(node),
          ),
          if (node.canRename)
            DevtoolsIconButton(
              key: ValueKey<String>('devtools_xray_rename_${node.uid}'),
              tooltip: s.xrayRename,
              icon: Icons.edit_outlined,
              onPressed: () => showXrayRenameDialog(context, controller: controller, node: node),
            ),
          DevtoolsIconButton(
            tooltip: s.xrayCopyId,
            icon: Icons.copy,
            onPressed: () => _copy(context, s, id),
          ),
        ],
      ),
      // Tapping a row copies its id in one tap.
      onTap: () => _copy(context, s, id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: GestureDetector(
                  // Tapping the suggested id edits it (rows without an id only).
                  onTap: node.canRename
                      ? () => showXrayRenameDialog(context, controller: controller, node: node)
                      : () => _copy(context, s, id),
                  child: Text(
                    id,
                    key: ValueKey<String>('devtools_xray_id_${node.uid}'),
                    style: t.code.copyWith(
                      fontSize: 13,
                      fontStyle: node.hasId || node.isCustom ? FontStyle.normal : FontStyle.italic,
                    ),
                  ),
                ),
              ),
              if (node.isCustom) ...[
                SizedBox(width: t.spacing.xs),
                DevtoolsPill(text: s.xrayCustomBadge, color: t.accent, fontSize: 10),
              ],
            ],
          ),
          Text(
            '${node.widgetType}${node.label != null ? '  -  ${node.label}' : ''}'
            '${node.onScreen ? '' : '  -  ${s.xrayOffScreen}'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.label.copyWith(color: t.textMuted),
          ),
          // Nothing to inject: offer what automation tools can use instead.
          if (node.usesA11yLocator)
            GestureDetector(
              key: ValueKey<String>('devtools_xray_a11y_${node.uid}'),
              onTap: () => _copy(context, s, node.a11yLabel!),
              child: Text(
                '${s.xrayA11yHint}: ${node.a11yLabel}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.label.copyWith(color: t.info),
              ),
            )
          // Nothing in app source points at this one. A framework-built widget
          // without an accessibility label used to show nothing at all here.
          else if (node.locateOnly || node.frameworkInternal)
            Text(
              s.xrayLocateOnlyHint,
              key: ValueKey<String>('devtools_xray_no_source_${node.uid}'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.label.copyWith(color: t.textMuted),
            ),
        ],
      ),
    );
  }
}

enum _ExportAction { copy, share, save }

/// "3 selected", Clear and the Export menu (copy / share / save to file).
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({required this.controller, this.onShare, this.saveSelection});

  final XrayController controller;
  final DevtoolsShareHandler? onShare;
  final XraySelectionSaver? saveSelection;

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }

  Future<void> _run(BuildContext context, DevtoolsStrings s, _ExportAction action) async {
    if (controller.pickCount == 0) {
      _toast(context, s.xraySelectionNothing);
      return;
    }
    final json = controller.exportSelection();
    switch (action) {
      case _ExportAction.copy:
        await Clipboard.setData(ClipboardData(text: json));
        if (context.mounted) _toast(context, s.xraySelectionCopied);
      case _ExportAction.share:
        await onShare?.call(json, subject: 'Xray selection');
      case _ExportAction.save:
        final file = await saveSelection?.call(json);
        if (context.mounted) {
          _toast(
            context,
            file == null ? s.xraySelectionSaveFailed : s.xraySelectionSaved(file.path),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    PopupMenuItem<_ExportAction> item(_ExportAction a, IconData icon, String label) =>
        PopupMenuItem<_ExportAction>(
          value: a,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: t.sizes.iconMd, color: t.textSecondary),
              SizedBox(width: t.spacing.md),
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.body),
              ),
            ],
          ),
        );
    final noSource = controller.picks.where((p) => !p.hasLocation).length;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.xraySelectedCount(controller.pickCount),
                  key: const ValueKey<String>('devtools_xray_pick_count'),
                  style: t.title.copyWith(fontWeight: FontWeight.w700),
                ),
                // Warn before the export, not after the CLI has run.
                if (noSource > 0)
                  Text(
                    s.xraySelectionNoSource(noSource),
                    key: const ValueKey<String>('devtools_xray_pick_no_source'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.label.copyWith(color: t.warning),
                  ),
              ],
            ),
          ),
          TextButton(
            key: const ValueKey<String>('devtools_xray_pick_clear'),
            onPressed: controller.clearPicks,
            child: Text(s.xrayClearSelection),
          ),
          PopupMenuButton<_ExportAction>(
            key: const ValueKey<String>('devtools_xray_export_menu'),
            tooltip: s.xrayExportSelection,
            color: t.surfaceVariant,
            iconSize: t.sizes.iconMd,
            iconColor: t.textSecondary,
            icon: const Icon(Icons.ios_share),
            onSelected: (a) => _run(context, s, a),
            itemBuilder: (_) => [
              item(_ExportAction.copy, Icons.copy_all, s.xraySelectionCopy),
              if (onShare != null) item(_ExportAction.share, Icons.ios_share, s.xraySelectionShare),
              if (saveSelection != null)
                item(_ExportAction.save, Icons.save_alt, s.xraySelectionSave),
            ],
          ),
        ],
      ),
    );
  }
}
