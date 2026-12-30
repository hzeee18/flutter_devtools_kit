import 'package:flutter/material.dart';

import '../../../core/devtools_strings.dart';
import '../../../core/devtools_theme.dart';
import '../../../core/ui/ui.dart';
import '../network_sim_store.dart';
import '../sim_input.dart';
import '../sim_rules.dart';

/// Network Simulation page: a master switch and the global rules (offline,
/// delay, forced error, mock response). Everything below the switch is
/// disabled while simulation is off.
class NetworkSimTab extends StatefulWidget {
  const NetworkSimTab({super.key, required this.store});

  final NetworkSimStore store;

  @override
  State<NetworkSimTab> createState() => _NetworkSimTabState();
}

class _NetworkSimTabState extends State<NetworkSimTab> {
  late final TextEditingController _delayCtrl;
  late final TextEditingController _jitterCtrl;
  late final TextEditingController _errBodyCtrl;
  late final TextEditingController _mockStatusCtrl;
  late final TextEditingController _mockHeadersCtrl;
  late final TextEditingController _mockBodyCtrl;

  /// Validation messages of the text fields; a non-null one means the field's
  /// text was not applied.
  String? _mockStatusError;
  String? _headersBadLine;
  String? _jsonError;

  NetworkSimStore get _store => widget.store;
  SimRules get _rules => _store.rules;

  @override
  void initState() {
    super.initState();
    final r = _rules;
    _delayCtrl = TextEditingController(text: '${r.delay.delay.inMilliseconds}');
    _jitterCtrl = TextEditingController(text: '${r.delay.jitter.inMilliseconds}');
    _errBodyCtrl = TextEditingController(text: r.error.body);
    _mockStatusCtrl = TextEditingController(text: '${r.mock.statusCode}');
    _mockHeadersCtrl = TextEditingController(text: SimInput.headersToText(r.mock.headers));
    _mockBodyCtrl = TextEditingController(text: r.mock.body);
  }

  @override
  void dispose() {
    _delayCtrl.dispose();
    _jitterCtrl.dispose();
    _errBodyCtrl.dispose();
    _mockStatusCtrl.dispose();
    _mockHeadersCtrl.dispose();
    _mockBodyCtrl.dispose();
    super.dispose();
  }

  void _set(SimRules next) => _store.update(next);

  void _applyPreset(SimDelayRule p) {
    _delayCtrl.text = '${p.delay.inMilliseconds}';
    _jitterCtrl.text = '${p.jitter.inMilliseconds}';
    _set(_rules.copyWith(delay: p.copyWith(enabled: true)));
  }

  void _onDelayText(String v) {
    final ms = int.tryParse(v.trim());
    if (ms == null || ms < 0) return;
    _set(
      _rules.copyWith(
        delay: _rules.delay.copyWith(delay: Duration(milliseconds: ms)),
      ),
    );
  }

  void _onJitterText(String v) {
    final ms = int.tryParse(v.trim());
    if (ms == null || ms < 0) return;
    _set(
      _rules.copyWith(
        delay: _rules.delay.copyWith(jitter: Duration(milliseconds: ms)),
      ),
    );
  }

  void _onMockStatusText(String v) {
    final code = SimInput.parseStatus(v);
    setState(() => _mockStatusError = code == null ? '' : null);
    if (code != null) _set(_rules.copyWith(mock: _rules.mock.copyWith(statusCode: code)));
  }

  void _onMockHeadersText(String v) {
    final parsed = SimInput.parseHeaders(v);
    setState(() => _headersBadLine = parsed.badLine);
    if (parsed.badLine == null) {
      _set(_rules.copyWith(mock: _rules.mock.copyWith(headers: parsed.headers)));
    }
  }

  void _onMockBodyText(String v) {
    final err = SimInput.jsonError(v);
    setState(() => _jsonError = err);
    if (err == null) _set(_rules.copyWith(mock: _rules.mock.copyWith(body: v)));
  }

  void _resetAll() {
    _store.reset();
    final r = _rules;
    _delayCtrl.text = '${r.delay.delay.inMilliseconds}';
    _jitterCtrl.text = '${r.delay.jitter.inMilliseconds}';
    _errBodyCtrl.text = r.error.body;
    _mockStatusCtrl.text = '${r.mock.statusCode}';
    _mockHeadersCtrl.text = SimInput.headersToText(r.mock.headers);
    _mockBodyCtrl.text = r.mock.body;
    setState(() {
      _mockStatusError = null;
      _headersBadLine = null;
      _jsonError = null;
    });
  }

  String _summary(DevtoolsStrings s) {
    if (!_store.enabled) return s.simSummaryOff;
    final r = _rules;
    final parts = <String>[
      if (r.offline) s.simSummaryOffline,
      if (!r.offline && r.delay.enabled)
        s.simSummaryDelay(r.delay.delay.inMilliseconds, r.delay.jitter.inMilliseconds),
      if (!r.offline && r.error.enabled) s.simSummaryError(r.error.kind, r.error.statusCode),
      if (!r.offline && !r.error.enabled && r.mock.enabled) s.simSummaryMock(r.mock.statusCode),
    ];
    return parts.isEmpty ? s.simSummaryNone : parts.join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final on = _store.enabled;
        final r = _rules;
        return ListView(
          padding: EdgeInsets.only(bottom: t.spacing.lg),
          children: [
            DevtoolsSwitchRow(
              key: const ValueKey<String>('devtools_sim_master'),
              value: on,
              onChanged: _store.setEnabled,
              title: s.simMaster,
              subtitle: s.simMasterHint,
            ),
            if (on) _ActiveBanner(text: s.simActiveBanner),
            _SummaryCard(title: s.simSummaryTitle, text: _summary(s), active: on),
            const DevtoolsDivider(),
            // Everything below is inert while the master switch is off.
            Opacity(
              opacity: on ? 1 : 0.4,
              child: IgnorePointer(
                ignoring: !on,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DevtoolsSwitchRow(
                      key: const ValueKey<String>('devtools_sim_offline'),
                      value: r.offline,
                      onChanged: (v) => _set(r.copyWith(offline: v)),
                      title: s.simOffline,
                      subtitle: s.simOfflineHint,
                    ),
                    const DevtoolsDivider(),
                    _buildDelay(s, t, r),
                    const DevtoolsDivider(),
                    _buildError(s, t, r),
                    const DevtoolsDivider(),
                    _buildMock(s, t, r),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: t.spacing.md,
                        vertical: t.spacing.sm,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: const ValueKey<String>('devtools_sim_reset'),
                          onPressed: _resetAll,
                          icon: Icon(Icons.restart_alt, size: t.sizes.iconMd),
                          label: Text(s.simReset),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _section(DevtoolsTheme t, List<Widget> children) => Padding(
    padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.md),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );

  Widget _buildDelay(DevtoolsStrings s, DevtoolsTheme t, SimRules r) {
    final presets = <(String, String, SimDelayRule)>[
      ('slow3g', s.simPresetSlow3g, SimDelayRule.slow3g),
      ('2g', s.simPreset2g, SimDelayRule.twoG),
      ('500', s.simPreset500, SimDelayRule.ms500),
      ('2s', s.simPreset2s, SimDelayRule.s2),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DevtoolsSwitchRow(
          key: const ValueKey<String>('devtools_sim_delay_switch'),
          value: r.delay.enabled,
          onChanged: (v) => _set(r.copyWith(delay: r.delay.copyWith(enabled: v))),
          title: s.simDelay,
          subtitle: s.simDelayHint,
        ),
        _section(t, [
          Wrap(
            spacing: t.spacing.xs,
            runSpacing: t.spacing.xs,
            children: [
              for (final p in presets)
                DevtoolsFilterChip(
                  key: ValueKey<String>('devtools_sim_preset_${p.$1}'),
                  label: p.$2,
                  selected:
                      r.delay.enabled &&
                      r.delay.delay == p.$3.delay &&
                      r.delay.jitter == p.$3.jitter,
                  onSelected: (_) => _applyPreset(p.$3),
                ),
            ],
          ),
          SizedBox(height: t.spacing.sm),
          Row(
            children: [
              Expanded(
                child: _NumberField(
                  key: const ValueKey<String>('devtools_sim_delay_ms'),
                  controller: _delayCtrl,
                  label: s.simDelayMs,
                  onChanged: _onDelayText,
                ),
              ),
              SizedBox(width: t.spacing.sm),
              Expanded(
                child: _NumberField(
                  key: const ValueKey<String>('devtools_sim_jitter_ms'),
                  controller: _jitterCtrl,
                  label: s.simJitterMs,
                  onChanged: _onJitterText,
                ),
              ),
            ],
          ),
        ]),
      ],
    );
  }

  Widget _buildError(DevtoolsStrings s, DevtoolsTheme t, SimRules r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DevtoolsSwitchRow(
          key: const ValueKey<String>('devtools_sim_error_switch'),
          value: r.error.enabled,
          onChanged: (v) => _set(r.copyWith(error: r.error.copyWith(enabled: v))),
          title: s.simError,
          subtitle: s.simErrorHint,
        ),
        _section(t, [
          Wrap(
            spacing: t.spacing.xs,
            runSpacing: t.spacing.xs,
            children: [
              for (final k in SimErrorKind.values)
                DevtoolsFilterChip(
                  key: ValueKey<String>('devtools_sim_error_kind_${k.name}'),
                  label: s.simErrorKindLabel(k),
                  selected: r.error.kind == k,
                  color: t.error,
                  onSelected: (_) => _set(r.copyWith(error: r.error.copyWith(kind: k))),
                ),
            ],
          ),
          if (r.error.kind == SimErrorKind.status) ...[
            SizedBox(height: t.spacing.sm),
            Text(s.simErrorStatusCode, style: t.label.copyWith(color: t.textMuted)),
            SizedBox(height: t.spacing.xs),
            Wrap(
              spacing: t.spacing.xs,
              runSpacing: t.spacing.xs,
              children: [
                for (final code in SimErrorRule.commonStatusCodes)
                  DevtoolsFilterChip(
                    key: ValueKey<String>('devtools_sim_error_status_$code'),
                    label: '$code',
                    selected: r.error.statusCode == code,
                    color: t.statusColor(code),
                    onSelected: (_) => _set(r.copyWith(error: r.error.copyWith(statusCode: code))),
                  ),
              ],
            ),
            SizedBox(height: t.spacing.sm),
            _TextArea(
              key: const ValueKey<String>('devtools_sim_error_body'),
              controller: _errBodyCtrl,
              label: s.simErrorBody,
              mono: true,
              minLines: 2,
              onChanged: (v) => _set(r.copyWith(error: r.error.copyWith(body: v))),
            ),
          ],
        ]),
      ],
    );
  }

  Widget _buildMock(DevtoolsStrings s, DevtoolsTheme t, SimRules r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DevtoolsSwitchRow(
          key: const ValueKey<String>('devtools_sim_mock_switch'),
          value: r.mock.enabled,
          onChanged: (v) => _set(r.copyWith(mock: r.mock.copyWith(enabled: v))),
          title: s.simMock,
          subtitle: s.simMockHint,
        ),
        _section(t, [
          if (r.error.enabled && r.mock.enabled)
            Text(s.simExclusiveNote, style: t.label.copyWith(color: t.warning)),
          SizedBox(
            width: 140,
            child: _NumberField(
              key: const ValueKey<String>('devtools_sim_mock_status'),
              controller: _mockStatusCtrl,
              label: s.simMockStatus,
              errorText: _mockStatusError == null ? null : s.simStatusInvalid,
              onChanged: _onMockStatusText,
            ),
          ),
          SizedBox(height: t.spacing.sm),
          _TextArea(
            key: const ValueKey<String>('devtools_sim_mock_headers'),
            controller: _mockHeadersCtrl,
            label: '${s.simMockHeaders} - ${s.simMockHeadersHint}',
            mono: true,
            minLines: 2,
            errorText: _headersBadLine == null
                ? null
                : '${s.simHeaderInvalid(_headersBadLine!)} ${s.simNotApplied}',
            onChanged: _onMockHeadersText,
          ),
          SizedBox(height: t.spacing.sm),
          _TextArea(
            key: const ValueKey<String>('devtools_sim_mock_body'),
            controller: _mockBodyCtrl,
            label: s.simMockBody,
            mono: true,
            minLines: 5,
            errorText: _jsonError == null
                ? null
                : '${s.simJsonInvalid(_jsonError!)} ${s.simNotApplied}',
            onChanged: _onMockBodyText,
          ),
          if (_jsonError == null)
            Padding(
              padding: EdgeInsets.only(top: t.spacing.xs),
              child: Text(
                s.simJsonValid,
                key: const ValueKey<String>('devtools_sim_json_ok'),
                style: t.label.copyWith(color: t.success),
              ),
            ),
        ]),
      ],
    );
  }
}

/// Prominent "simulation is on" strip: same green as the Xray active dot.
class _ActiveBanner extends StatelessWidget {
  const _ActiveBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Container(
      key: const ValueKey<String>('devtools_sim_banner'),
      margin: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
      padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
      decoration: BoxDecoration(
        color: t.success.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: t.success),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: t.success, shape: BoxShape.circle),
          ),
          SizedBox(width: t.spacing.sm),
          Expanded(
            child: Text(
              text,
              style: t.label.copyWith(color: t.success, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.title, required this.text, required this.active});

  final String title;
  final String text;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$title:', style: t.label.copyWith(color: t.textMuted)),
          SizedBox(width: t.spacing.sm),
          Expanded(
            child: Text(
              text,
              key: const ValueKey<String>('devtools_sim_summary'),
              style: t.code.copyWith(color: active ? t.textPrimary : t.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    super.key,
    required this.controller,
    required this.label,
    required this.onChanged,
    this.errorText,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      onChanged: onChanged,
      style: t.code,
      cursorColor: t.accent,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: t.label.copyWith(color: t.textMuted),
        errorText: errorText,
        errorStyle: t.label.copyWith(color: t.error),
      ),
    );
  }
}

class _TextArea extends StatelessWidget {
  const _TextArea({
    super.key,
    required this.controller,
    required this.label,
    required this.onChanged,
    this.mono = false,
    this.minLines = 3,
    this.errorText,
  });

  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;
  final bool mono;
  final int minLines;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return TextField(
      controller: controller,
      onChanged: onChanged,
      minLines: minLines,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      style: mono ? t.code : t.body,
      cursorColor: t.accent,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: t.label.copyWith(color: t.textMuted),
        alignLabelWithHint: true,
        errorText: errorText,
        errorMaxLines: 3,
        errorStyle: t.label.copyWith(color: t.error),
      ),
    );
  }
}
