import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/devtools_config.dart';
import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../../core/ui_utils.dart';
import '../devtools_logger.dart';
import '../log_entry.dart';
import '../log_filter.dart';

/// Console UI: source / level / tag filters, search, mute patterns,
/// expandable entries, export and a runtime console-capture switch.
class LogsTab extends StatefulWidget {
  const LogsTab({
    super.key,
    required this.logger,
    required this.consoleCapture,
    required this.onConsoleCaptureChanged,
    this.onShare,
  });

  final DevtoolsLogger logger;

  /// Current console-capture state (listenable).
  final ValueListenable<bool> consoleCapture;
  final ValueChanged<bool> onConsoleCaptureChanged;
  final DevtoolsShareHandler? onShare;

  @override
  State<LogsTab> createState() => _LogsTabState();
}

class _LogsTabState extends State<LogsTab> {
  LogFilter _filter = const LogFilter();
  bool _showFilters = false;
  final TextEditingController _muteController = TextEditingController();

  @override
  void dispose() {
    _muteController.dispose();
    super.dispose();
  }

  String _sourceLabel(DevtoolsStrings s, LogSource src) => switch (src) {
    LogSource.app => s.sourceApp,
    LogSource.console => s.sourceConsole,
    LogSource.flutterError => s.sourceFlutterErrors,
  };

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[widget.logger, widget.consoleCapture]),
      builder: (context, _) {
        final tags = widget.logger.tags;
        if (_filter.tag != null && !tags.contains(_filter.tag)) {
          _filter = _filter.copyWith(tag: null);
        }
        final items = widget.logger.filter(_filter).reversed.toList();
        final captureOn = widget.consoleCapture.value;
        return Column(
          children: [
            DevtoolsSwitchRow(
              key: const ValueKey<String>('devtools_logs_console_switch'),
              value: captureOn,
              onChanged: widget.onConsoleCaptureChanged,
              title: s.logsCaptureConsole,
              subtitle: s.logsCaptureConsoleHint,
            ),
            const DevtoolsDivider(),
            DevtoolsToolbar(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DevtoolsSearchField(
                        key: const ValueKey<String>('devtools_logs_search'),
                        hint: s.logsSearchHint,
                        onChanged: (v) => setState(() => _filter = _filter.copyWith(query: v)),
                      ),
                    ),
                    DevtoolsIconButton(
                      tooltip: s.logsFilters,
                      selected: _showFilters,
                      icon: Icons.filter_list,
                      selectedIcon: Icons.filter_list_off,
                      onPressed: () => setState(() => _showFilters = !_showFilters),
                    ),
                    DevtoolsIconButton(
                      tooltip: s.copyAll,
                      icon: Icons.copy_all,
                      onPressed: () => UiUtils.copy(
                        context,
                        widget.logger.exportText(items.reversed),
                        s.logsCopied,
                      ),
                    ),
                    if (widget.onShare != null)
                      DevtoolsIconButton(
                        tooltip: s.shareAll,
                        icon: Icons.ios_share,
                        onPressed: () => widget.onShare!(
                          widget.logger.exportText(items.reversed),
                          subject: 'Logs',
                        ),
                      ),
                    DevtoolsIconButton(
                      tooltip: s.clear,
                      icon: Icons.delete_sweep_outlined,
                      onPressed: widget.logger.clear,
                    ),
                  ],
                ),
                if (_showFilters) _buildFilters(context, s, tags),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    s.logCount(items.length),
                    style: t.label.copyWith(color: t.textMuted),
                  ),
                ),
              ],
            ),
            Expanded(
              child: items.isEmpty
                  ? DevtoolsEmptyState(message: s.logsEmpty, icon: Icons.receipt_long_outlined)
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const DevtoolsDivider(),
                      itemBuilder: (context, i) => _LogTile(entry: items[i]),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilters(BuildContext context, DevtoolsStrings s, List<String> tags) {
    final t = DevtoolsTheme.of(context);
    final mutes = widget.logger.mutePatterns;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: t.spacing.sm,
          runSpacing: t.spacing.sm,
          children: [
            for (final src in LogSource.values)
              DevtoolsFilterChip(
                key: ValueKey<String>('devtools_logs_source_${src.name}'),
                label: _sourceLabel(s, src),
                selected: _filter.sources.contains(src),
                onSelected: (on) => setState(() {
                  final next = Set<LogSource>.of(_filter.sources);
                  on ? next.add(src) : next.remove(src);
                  _filter = _filter.copyWith(sources: next);
                }),
              ),
          ],
        ),
        SizedBox(height: t.spacing.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final level in LogLevel.values)
                Padding(
                  padding: EdgeInsets.only(right: t.spacing.sm),
                  child: DevtoolsFilterChip(
                    label: s.levelName(level),
                    selected: _filter.minLevel == level,
                    color: t.levelColor(level),
                    onSelected: (_) => setState(() => _filter = _filter.copyWith(minLevel: level)),
                  ),
                ),
              if (tags.isNotEmpty)
                DropdownButton<String?>(
                  value: _filter.tag,
                  underline: const SizedBox.shrink(),
                  dropdownColor: t.surfaceVariant,
                  style: t.label.copyWith(color: t.textPrimary),
                  iconEnabledColor: t.textSecondary,
                  hint: Text(s.allTags),
                  items: [
                    DropdownMenuItem<String?>(value: null, child: Text(s.allTags)),
                    for (final tag in tags) DropdownMenuItem<String?>(value: tag, child: Text(tag)),
                  ],
                  onChanged: (v) => setState(() => _filter = _filter.copyWith(tag: v)),
                ),
            ],
          ),
        ),
        SizedBox(height: t.spacing.sm),
        DevtoolsSearchField(
          key: const ValueKey<String>('devtools_logs_mute'),
          controller: _muteController,
          icon: Icons.volume_off_outlined,
          hint: s.logsMuteHint,
          onChanged: null,
          onSubmitted: (v) {
            widget.logger.addMutePattern(v);
            _muteController.clear();
          },
        ),
        if (mutes.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: t.spacing.sm),
            child: Wrap(
              spacing: t.spacing.sm,
              runSpacing: t.spacing.sm,
              children: [
                for (final m in mutes)
                  InputChip(
                    label: Text(m, style: t.code.copyWith(fontSize: 12)),
                    backgroundColor: t.surfaceVariant,
                    side: BorderSide(color: t.border),
                    deleteIconColor: t.textSecondary,
                    onDeleted: () => widget.logger.removeMutePattern(m),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _LogTile extends StatefulWidget {
  const _LogTile({required this.entry});
  final LogEntry entry;

  @override
  State<_LogTile> createState() => _LogTileState();
}

class _LogTileState extends State<_LogTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final e = widget.entry;
    final color = t.levelColor(e.level);
    final hasMore = e.stackTrace != null || e.error != null || e.message.length > 160;
    return DevtoolsListRow(
      onTap: hasMore ? () => setState(() => _expanded = !_expanded) : null,
      onLongPress: () => UiUtils.copy(context, e.toText(), s.copied),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: t.sizes.badgeSize,
                height: t.sizes.badgeSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(t.radius.sm),
                ),
                child: Text(
                  e.level.short,
                  style: t.label.copyWith(
                    color: t.onSolid,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Text(UiUtils.formatTime(e.time), style: t.label.copyWith(color: t.textMuted)),
              if (e.tag != null) ...[
                SizedBox(width: t.spacing.sm),
                DevtoolsPill(text: e.tag!, color: color, fontSize: 11),
              ],
              const Spacer(),
              if (hasMore)
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  size: t.sizes.iconMd,
                  color: t.textMuted,
                ),
            ],
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            e.message,
            maxLines: _expanded ? null : 3,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: t.code,
          ),
          if (_expanded && e.error != null)
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs),
              child: SelectableText('${s.error}: ${e.error}', style: t.code.copyWith(color: color)),
            ),
          if (_expanded && e.stackTrace != null) ...[
            SizedBox(height: t.spacing.sm),
            Text(s.stackTrace, style: t.label.copyWith(color: t.textMuted)),
            SelectableText(
              e.stackTrace.toString().trimRight(),
              style: t.code.copyWith(fontSize: 11, color: t.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
