import 'package:flutter/material.dart';

import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../../core/ui_utils.dart';
import '../route_entry.dart';
import '../route_filter.dart';
import '../router_store.dart';
import 'route_detail_page.dart';

/// Router inspector: the live navigation stack and the event history.
class RouterTab extends StatefulWidget {
  const RouterTab({super.key, required this.store});

  final RouterStore store;

  @override
  State<RouterTab> createState() => _RouterTabState();
}

class _RouterTabState extends State<RouterTab> {
  RouteFilter _filter = const RouteFilter();

  void _toggleType(RouteEventType type, bool on) {
    final next = <RouteEventType>{..._filter.types};
    on ? next.add(type) : next.remove(type);
    setState(() => _filter = _filter.copyWith(types: next));
  }

  void _open(RouteEntry entry) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => RouteDetailPage(entry: entry)));

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        if (!widget.store.observerInstalled) {
          return DevtoolsEmptyState(
            key: const ValueKey<String>('devtools_router_not_installed'),
            message: s.routerNotInstalled,
            icon: Icons.alt_route,
          );
        }
        final stacks = widget.store.stacks;
        final history = RouteFilter.apply(widget.store.history.reversed, _filter);
        final multi = stacks.length > 1;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.xs, t.spacing.md, 0),
                child: DevtoolsSectionHeader(
                  title: s.routerStack,
                  trailing: Text(
                    s.routerRouteCount(stacks.values.fold(0, (n, l) => n + l.length)),
                    style: t.label.copyWith(color: t.textMuted),
                  ),
                ),
              ),
            ),
            if (stacks.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(t.spacing.lg),
                  child: Text(
                    s.routerEmpty,
                    key: const ValueKey<String>('devtools_router_empty'),
                    style: t.body.copyWith(color: t.textMuted),
                  ),
                ),
              ),
            for (final e in stacks.entries) ...[
              if (multi)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
                    child: Text('${s.routerNavigator}: ${e.key}', style: t.label),
                  ),
                ),
              // Top of the stack first.
              SliverList.separated(
                itemCount: e.value.length,
                separatorBuilder: (_, _) => const DevtoolsDivider(),
                itemBuilder: (context, i) {
                  final entry = e.value[e.value.length - 1 - i];
                  return _StackRow(entry: entry, onTap: () => _open(entry));
                },
              ),
            ],
            const SliverToBoxAdapter(child: DevtoolsDivider()),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
                child: DevtoolsSectionHeader(
                  title: s.routerHistory,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.routerEventCount(history.length),
                        style: t.label.copyWith(color: t.textMuted),
                      ),
                      DevtoolsIconButton(
                        tooltip: s.routerClearHistory,
                        onPressed: widget.store.clearHistory,
                        icon: Icons.delete_sweep_outlined,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: DevtoolsToolbar(
                children: [
                  DevtoolsSearchField(
                    key: const ValueKey<String>('devtools_router_search'),
                    hint: s.routerSearchHint,
                    onChanged: (v) => setState(() => _filter = _filter.copyWith(query: v)),
                  ),
                  Wrap(
                    spacing: t.spacing.xs,
                    runSpacing: t.spacing.xs,
                    children: [
                      for (final type in RouteEventType.values)
                        DevtoolsFilterChip(
                          key: ValueKey<String>('devtools_router_filter_${type.name}'),
                          label: s.routerEventName(type),
                          selected: _filter.types.contains(type),
                          color: _typeColor(t, type),
                          onSelected: (v) => _toggleType(type, v),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (history.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(t.spacing.lg),
                  child: Text(s.routerHistoryEmpty, style: t.body.copyWith(color: t.textMuted)),
                ),
              )
            else
              SliverList.separated(
                itemCount: history.length,
                separatorBuilder: (_, _) => const DevtoolsDivider(),
                itemBuilder: (context, i) =>
                    _HistoryRow(entry: history[i], onTap: () => _open(history[i])),
              ),
            SliverToBoxAdapter(child: SizedBox(height: t.spacing.xl)),
          ],
        );
      },
    );
  }
}

/// Color of an event type, from theme tokens only.
Color _typeColor(DevtoolsTheme t, RouteEventType type) => switch (type) {
  RouteEventType.push => t.success,
  RouteEventType.pop => t.warning,
  RouteEventType.replace => t.info,
  RouteEventType.remove => t.error,
};

class _StackRow extends StatelessWidget {
  const _StackRow({required this.entry, required this.onTap});

  final RouteEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final row = DevtoolsListRow(
      onTap: onTap,
      leading: DevtoolsPill(
        key: ValueKey<String>('devtools_router_depth_${entry.id}'),
        text: '#${entry.depth}',
        color: entry.isCurrent ? t.accent : t.textMuted,
        minWidth: 32,
      ),
      trailing: entry.isCurrent ? DevtoolsPill(text: s.routerCurrent, color: t.success) : null,
      child: _RouteTitle(entry: entry),
    );
    if (!entry.isCurrent) return row;
    return ColoredBox(
      key: const ValueKey<String>('devtools_router_current_row'),
      color: t.accent.withValues(alpha: 0.12),
      child: row,
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry, required this.onTap});

  final RouteEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return DevtoolsListRow(
      onTap: onTap,
      leading: DevtoolsPill(
        text: s.routerEventName(entry.type),
        color: _typeColor(t, entry.type),
        minWidth: 56,
      ),
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            UiUtils.formatTime(entry.timestamp),
            style: t.label.copyWith(color: t.textSecondary),
          ),
          Text(s.routerDepth(entry.depth), style: t.label.copyWith(color: t.textMuted)),
        ],
      ),
      child: _RouteTitle(entry: entry, showPrevious: true),
    );
  }
}

/// Name (monospace), then param summary / previous route (monospace, muted).
class _RouteTitle extends StatelessWidget {
  const _RouteTitle({required this.entry, this.showPrevious = false});

  final RouteEntry entry;
  final bool showPrevious;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final sub = <String>[
      if (entry.location != null && entry.location != entry.name) entry.location!,
      if (entry.hasParams && entry.location == null) entry.paramsSummary,
      if (showPrevious && entry.previousName != null) '<- ${entry.previousName}',
    ].join('   ');
    final values = entry.argumentsText ?? entry.extraText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          entry.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t.code.copyWith(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        if (sub.isNotEmpty)
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.code.copyWith(color: t.textMuted, fontSize: 11),
          ),
        if (values != null)
          Text(
            values.replaceAll(RegExp(r'\s*\n\s*'), ' '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.code.copyWith(color: t.textSecondary, fontSize: 11),
          ),
      ],
    );
  }
}
