import 'package:flutter/material.dart';

import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../../core/ui_utils.dart';
import '../devtools_logger.dart';

/// What build this is, on screen instead of only inside a copied report.
///
/// Collapsed by default: the answer is needed now and then, the logs are
/// needed always, so it must not push them down. The one-line summary is
/// enough for the usual question ("which build is this?") without opening it.
class BuildInfoPanel extends StatefulWidget {
  const BuildInfoPanel({super.key, required this.logger});

  final DevtoolsLogger logger;

  @override
  State<BuildInfoPanel> createState() => _BuildInfoPanelState();
}

class _BuildInfoPanelState extends State<BuildInfoPanel> {
  bool _open = false;

  /// `Key: value` per line, the same shape the crash report uses, so a line
  /// pasted into a ticket reads the same wherever it came from.
  String _asText(Map<String, String> info) =>
      info.entries.map((e) => '${e.key}: ${e.value}').join('\n');

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final info = widget.logger.buildInfo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DevtoolsListRow(
          key: const ValueKey<String>('devtools_logs_build_info'),
          onTap: () => setState(() => _open = !_open),
          trailing: _open
              ? DevtoolsIconButton(
                  key: const ValueKey<String>('devtools_logs_build_info_copy'),
                  tooltip: s.copyAll,
                  icon: Icons.copy_all,
                  onPressed: () => UiUtils.copy(context, _asText(info), s.copied),
                )
              : null,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.logsBuildInfo, style: t.body),
                    Text(
                      _summary(info),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.label.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
              Icon(
                _open ? Icons.expand_less : Icons.expand_more,
                size: t.sizes.iconMd,
                color: t.textMuted,
              ),
            ],
          ),
        ),
        if (_open)
          Padding(
            padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in info.entries)
                  Padding(
                    padding: EdgeInsets.only(bottom: t.spacing.xs),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 120,
                          child: Text(e.key, style: t.label.copyWith(color: t.textMuted)),
                        ),
                        Expanded(child: SelectableText(e.value, style: t.code)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// The few facts the question is usually about, on one line.
  String _summary(Map<String, String> info) => <String>[
    for (final key in const <String>['App version', 'Platform', 'Build mode'])
      if (info[key] != null) info[key]!,
  ].join('  ·  ');
}
