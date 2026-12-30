import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/devtools_config.dart';
import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../../core/ui_utils.dart';
import '../../core/value_formatter.dart';
import '../devtools_logger.dart';
import '../log_entry.dart';
import '../log_filter.dart';
import 'build_info_panel.dart';
import 'log_files_page.dart';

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
        // Oldest first; rows are read newest first by index (no reversed copy).
        final items = widget.logger.filter(_filter);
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
            BuildInfoPanel(logger: widget.logger),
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
                      onPressed: () =>
                          UiUtils.copy(context, widget.logger.exportText(items), s.logsCopied),
                    ),
                    if (widget.onShare != null)
                      DevtoolsIconButton(
                        tooltip: s.shareAll,
                        icon: Icons.ios_share,
                        onPressed: () =>
                            widget.onShare!(widget.logger.exportText(items), subject: 'Logs'),
                      ),
                    DevtoolsIconButton(
                      tooltip: s.clear,
                      icon: Icons.delete_sweep_outlined,
                      onPressed: widget.logger.clear,
                    ),
                    const DevtoolsTypesToggle(),
                    _MoreMenu(logger: widget.logger, onShare: widget.onShare),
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
                      itemBuilder: (context, i) => _LogTile(
                        key: ValueKey<int>(items[items.length - 1 - i].id),
                        entry: items[items.length - 1 - i],
                      ),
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
  const _LogTile({super.key, required this.entry});
  final LogEntry entry;

  @override
  State<_LogTile> createState() => _LogTileState();
}

class _LogTileState extends State<_LogTile> {
  /// Lines shown before a message is cut.
  static const int _collapsedLines = 3;

  bool _expanded = false;

  /// Whether this entry has anything hidden. Written while the message is laid
  /// out and read when the row is tapped, which happens after that frame, so
  /// the tap always sees the measured value.
  bool _canExpand = false;

  /// Whether [text] needs more than [_collapsedLines] at [maxWidth]. Measuring
  /// beats guessing from the character count: a short single-line message still
  /// wraps past three lines on a narrow screen.
  static bool _isClipped(BuildContext context, String text, TextStyle style, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: _collapsedLines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth);
    final exceeded = painter.didExceedMaxLines;
    painter.dispose();
    return exceeded;
  }

  /// Built the first time the tile is expanded, then reused.
  late final FormattedValue _errorValue = DevtoolsValueFormatter.format(widget.entry.error);

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final e = widget.entry;
    final color = t.levelColor(e.level);
    final extras = e.stackTrace != null || e.error != null;
    return DevtoolsListRow(
      onTap: () {
        if (!_canExpand) return;
        setState(() => _expanded = !_expanded);
      },
      onLongPress: () => UiUtils.copy(context, e.toText(), s.copied),
      // The builder's width is exactly the message's, so the measurement below
      // matches what is really painted.
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Always measured collapsed, so the affordance does not vanish once
          // the entry is open.
          final hasMore = extras || _isClipped(context, e.message, t.code, constraints.maxWidth);
          _canExpand = hasMore;
          return Column(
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
                maxLines: _expanded ? null : _collapsedLines,
                overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
                style: t.code,
              ),
              if (_expanded && e.error != null)
                Padding(
                  padding: EdgeInsets.only(top: t.spacing.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.error, style: t.label.copyWith(color: t.textMuted)),
                      DevtoolsValueView(value: _errorValue, color: color),
                    ],
                  ),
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
          );
        },
      ),
    );
  }
}

enum _MoreAction { shareReport, copyReport, saveReport, files }

/// Crash report actions and the log files page.
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.logger, required this.onShare});

  final DevtoolsLogger logger;
  final DevtoolsShareHandler? onShare;

  Future<void> _run(BuildContext context, _MoreAction action) async {
    final s = DevtoolsStrings.of(context);
    switch (action) {
      case _MoreAction.shareReport:
        final report = logger.buildReport();
        if (onShare != null) {
          await onShare!(report, subject: 'Devtools report');
        } else {
          await UiUtils.copy(context, report, s.reportCopied); // fallback
        }
      case _MoreAction.copyReport:
        await UiUtils.copy(context, logger.buildReport(), s.reportCopied);
      case _MoreAction.saveReport:
        final file = await logger.saveReport();
        if (!context.mounted) return;
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(file == null ? s.reportSaveFailed : s.reportSaved(file.path)),
              behavior: SnackBarBehavior.floating,
            ),
          );
      case _MoreAction.files:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => LogFilesPage(logger: logger, onShare: onShare),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    PopupMenuItem<_MoreAction> item(_MoreAction a, IconData icon, String label) =>
        PopupMenuItem<_MoreAction>(
          value: a,
          child: Row(
            children: [
              Icon(icon, size: t.sizes.iconMd, color: t.textSecondary),
              SizedBox(width: t.spacing.md),
              Text(label, style: t.body),
            ],
          ),
        );
    return PopupMenuButton<_MoreAction>(
      key: const ValueKey<String>('devtools_logs_more'),
      tooltip: s.logsMore,
      color: t.surfaceVariant,
      iconSize: t.sizes.iconMd,
      iconColor: t.textSecondary,
      icon: const Icon(Icons.more_vert),
      onSelected: (a) => _run(context, a),
      itemBuilder: (_) => [
        item(_MoreAction.shareReport, Icons.ios_share, s.reportShare),
        item(_MoreAction.copyReport, Icons.copy_all, s.reportCopy),
        item(_MoreAction.saveReport, Icons.save_alt, s.reportSave),
        item(_MoreAction.files, Icons.folder_open_outlined, s.logFiles),
      ],
    );
  }
}
