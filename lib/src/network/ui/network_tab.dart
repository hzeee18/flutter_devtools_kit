import 'package:flutter/material.dart';

import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../../core/ui_utils.dart';
import '../network_entry.dart';
import '../network_store.dart';
import 'network_detail_page.dart';

/// Request list with search and error filter.
class NetworkTab extends StatefulWidget {
  const NetworkTab({super.key, required this.store});

  final NetworkStore store;

  @override
  State<NetworkTab> createState() => _NetworkTabState();
}

class _NetworkTabState extends State<NetworkTab> {
  String _query = '';
  bool _errorsOnly = false;

  List<NetworkEntry> _visible() {
    final q = _query.trim().toLowerCase();
    return widget.store.entries.reversed.where((e) {
      if (_errorsOnly && !e.isError) return false;
      if (q.isEmpty) return true;
      return e.uri.toString().toLowerCase().contains(q) ||
          e.method.toLowerCase().contains(q) ||
          '${e.statusCode ?? ''}'.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final items = _visible();
        return Column(
          children: [
            DevtoolsToolbar(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DevtoolsSearchField(
                        key: const ValueKey<String>('devtools_network_search'),
                        hint: s.networkSearchHint,
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                    SizedBox(width: t.spacing.xs),
                    DevtoolsIconButton(
                      tooltip: s.clear,
                      onPressed: widget.store.clear,
                      icon: Icons.delete_sweep_outlined,
                    ),
                  ],
                ),
                Row(
                  children: [
                    DevtoolsFilterChip(
                      label: s.filterErrors,
                      selected: _errorsOnly,
                      color: t.error,
                      onSelected: (v) => setState(() => _errorsOnly = v),
                    ),
                    const Spacer(),
                    Text(s.requestCount(items.length), style: t.label.copyWith(color: t.textMuted)),
                  ],
                ),
              ],
            ),
            Expanded(
              child: items.isEmpty
                  ? DevtoolsEmptyState(
                      message: s.networkEmpty,
                      icon: Icons.swap_vert_circle_outlined,
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const DevtoolsDivider(),
                      itemBuilder: (context, i) =>
                          _NetworkRow(entry: items[i], store: widget.store),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _NetworkRow extends StatelessWidget {
  const _NetworkRow({required this.entry, required this.store});

  final NetworkEntry entry;
  final NetworkStore store;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final color = t.statusColor(entry.statusCode, failed: entry.hasFailed);
    final statusText = entry.hasFailed
        ? 'ERR'
        : (entry.statusCode?.toString() ?? (entry.isPending ? '...' : '-'));
    return DevtoolsListRow(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => NetworkDetailPage(entry: entry, store: store),
        ),
      ),
      leading: DevtoolsPill(text: statusText, color: color, minWidth: 46),
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            entry.isPending ? s.pending : UiUtils.formatDuration(entry.duration),
            style: t.label.copyWith(color: t.textSecondary),
          ),
          Text(
            UiUtils.formatBytes(entry.responseSize),
            style: t.label.copyWith(color: t.textMuted),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: entry.method,
                  style: TextStyle(color: t.methodColor(entry.method), fontWeight: FontWeight.w700),
                ),
                TextSpan(text: '  ${entry.path}'),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.code.copyWith(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Text(
            entry.host,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.code.copyWith(color: t.textMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
