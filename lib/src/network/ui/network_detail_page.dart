import 'package:flutter/material.dart';

import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../../core/ui/ui.dart';
import '../../core/ui_utils.dart';
import '../../core/value_formatter.dart';
import '../curl_builder.dart';
import '../network_entry.dart';
import '../network_store.dart';
import '../sim/sim_endpoint.dart';
import '../sim/ui/sim_pills.dart';
import '../sim/ui/sim_rule_editor.dart';

/// Detail of one request: overview, request and response tabs.
class NetworkDetailPage extends StatelessWidget {
  const NetworkDetailPage({super.key, required this.entry, required this.store});

  /// Opens the endpoint rule editor with this request's method and URL already
  /// filled in, and keeps whatever comes back.
  Future<void> _simulate(BuildContext context) async {
    final rule = await showSimRuleEditor(
      context,
      suggestedPattern: SimMatcher.patternFor(entry.uri),
      suggestedMethod: entry.method,
    );
    if (rule == null || !context.mounted) return;
    store.sim.addEndpointRule(rule);
    // The list it lands in is on another page, and simulation is off by
    // default, so saying nothing would read as the button doing nothing.
    final s = DevtoolsStrings.of(context);
    UiUtils.toast(context, store.sim.enabled ? s.simRuleAdded : s.simRuleAddedOff);
  }

  final NetworkEntry entry;
  final NetworkStore store;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return DefaultTabController(
      length: 3,
      child: DevtoolsScaffold(
        appBar: DevtoolsAppBar(
          title: '${entry.method} ${entry.path}',
          actions: [
            const DevtoolsTypesToggle(),
            DevtoolsIconButton(
              tooltip: s.copyCurl,
              icon: Icons.terminal,
              onPressed: () => UiUtils.copy(context, CurlBuilder.build(entry), s.curlCopied),
            ),
            DevtoolsIconButton(
              tooltip: s.copyUrl,
              icon: Icons.link,
              onPressed: () => UiUtils.copy(context, entry.uri.toString(), s.urlCopied),
            ),
            // Rules are meant to be made from a request that was just seen,
            // not typed from scratch on a phone keyboard.
            DevtoolsIconButton(
              key: const ValueKey<String>('devtools_network_simulate'),
              tooltip: s.simSimulateThis,
              icon: Icons.network_check,
              onPressed: () => _simulate(context),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(kTextTabBarHeight),
            child: TabBar(
              dividerColor: Colors.transparent,
              tabs: [
                Tab(text: s.overview),
                Tab(text: s.request),
                Tab(text: s.response),
              ],
            ),
          ),
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) => ColoredBox(
            color: t.background,
            child: TabBarView(
              children: [
                _Overview(entry: entry),
                _Section(
                  headers: entry.requestHeaders,
                  body: entry.requestBody,
                  pretty: entry.requestBodyPretty,
                  typed: entry.requestBodyTyped,
                  size: entry.requestBodySize,
                  truncated: entry.requestBodyTruncated,
                ),
                _Section(
                  headers: entry.responseHeaders,
                  body: entry.responseBody,
                  pretty: entry.responseBodyPretty,
                  typed: entry.responseBodyTyped,
                  size: entry.responseSize,
                  truncated: entry.responseBodyTruncated,
                  error: entry.error,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.entry});
  final NetworkEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final color = t.statusColor(entry.statusCode, failed: entry.hasFailed);
    final status = entry.hasFailed
        ? s.failed
        : entry.statusCode == null
        ? s.pending
        : '${entry.statusCode} ${entry.statusMessage ?? ''}'.trim();
    final rows = <(String, String, Color?, bool)>[
      (s.url, entry.uri.toString(), null, true),
      (s.method, entry.method, t.methodColor(entry.method), true),
      (s.status, status, color, false),
      if (entry.error != null) (s.error, entry.error!, t.error, true),
      (
        s.duration,
        entry.isPending ? s.pending : UiUtils.formatDuration(entry.duration),
        null,
        false,
      ),
      (s.started, UiUtils.formatTime(entry.startedAt), null, false),
      (s.finished, entry.endedAt == null ? '-' : UiUtils.formatTime(entry.endedAt!), null, false),
      ('${s.request} ${s.size}', UiUtils.formatBytes(entry.requestBodySize), null, false),
      ('${s.response} ${s.size}', UiUtils.formatBytes(entry.responseSize), null, false),
      (s.source, entry.source.name, null, false),
    ];
    final sim = entry.simulation;
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        if (sim != null)
          Container(
            key: const ValueKey<String>('devtools_network_sim_note'),
            margin: EdgeInsets.only(bottom: t.spacing.md),
            padding: EdgeInsets.all(t.spacing.md),
            decoration: BoxDecoration(
              color: t.special.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(t.radius.md),
              border: Border.all(color: t.special),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.simRuleApplied,
                  style: t.label.copyWith(color: t.textPrimary, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: t.spacing.xs),
                SimPills(simulation: sim),
                SizedBox(height: t.spacing.xs),
                Text(s.simNoteSimulated, style: t.label.copyWith(color: t.textSecondary)),
              ],
            ),
          ),
        for (final r in rows)
          DevtoolsKeyValueRow(
            label: r.$1,
            value: r.$2,
            valueColor: r.$3,
            bold: r.$3 != null,
            mono: r.$4,
          ),
        SizedBox(height: t.spacing.sm),
        FilledButton.icon(
          onPressed: () => UiUtils.copy(context, CurlBuilder.build(entry), s.curlCopied),
          icon: Icon(Icons.terminal, size: t.sizes.iconMd),
          label: Text(s.copyCurl),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.headers,
    required this.body,
    required this.pretty,
    required this.typed,
    required this.size,
    required this.truncated,
    this.error,
  });

  final Map<String, String> headers;
  final String? body;

  /// Memoized on the entry: built on the first display, not at capture.
  final String? pretty;
  final FormattedValue? typed;
  final int? size;
  final bool truncated;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final text = pretty ?? body;
    final mono = t.code;
    // JSON bodies are shown field by field with their types; the copy button
    // still copies the pretty text. Huge bodies stay plain text.
    final json = typed;
    return ListView(
      padding: EdgeInsets.all(t.spacing.md),
      children: [
        if (error != null)
          Padding(
            padding: EdgeInsets.only(bottom: t.spacing.sm),
            child: Text(error!, style: t.code.copyWith(color: t.error)),
          ),
        DevtoolsSectionHeader(title: s.headers, subtitle: s.headersMaskedNote),
        SizedBox(height: t.spacing.xs),
        if (headers.isEmpty)
          Text(s.noHeaders, style: t.body.copyWith(color: t.textMuted))
        else
          for (final e in headers.entries)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.spacing.xs / 2),
              child: DevtoolsTypedRow(keyText: e.key, valueText: e.value, type: 'String'),
            ),
        SizedBox(height: t.spacing.md),
        const DevtoolsDivider(),
        SizedBox(height: t.spacing.sm),
        DevtoolsSectionHeader(
          title: '${s.body} (${UiUtils.formatBytes(size)})',
          trailing: text != null && text.isNotEmpty
              ? TextButton.icon(
                  onPressed: () => UiUtils.copy(context, text, s.bodyCopied),
                  icon: Icon(Icons.copy, size: t.sizes.iconSm),
                  label: Text(s.copyBody),
                )
              : null,
        ),
        if (truncated) Text(s.bodyTruncated, style: t.label.copyWith(color: t.warning)),
        SizedBox(height: t.spacing.xs),
        if (text == null || text.isEmpty)
          Text(s.noBody, style: t.body.copyWith(color: t.textMuted))
        else
          Container(
            padding: EdgeInsets.all(t.spacing.md),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(t.radius.md),
              border: Border.all(color: t.border),
            ),
            child: json != null
                ? DevtoolsValueView(value: json)
                : SelectableText(text, style: mono),
          ),
      ],
    );
  }
}
