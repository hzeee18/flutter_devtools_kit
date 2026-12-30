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
    // Latency is dropped for an offline request, which never leaves.
    final delayCounts = r.delay.enabled && !(r.effect == SimEffect.fail && r.offline);
    final parts = <String>[
      if (delayCounts)
        s.simSummaryDelay(r.delay.delay.inMilliseconds, r.delay.jitter.inMilliseconds),
      if (r.effect == SimEffect.fail)
        if (r.failure == SimFailure.offline)
          s.simSummaryOffline
        else
          s.simSummaryError(r.error.kind, r.error.statusCode),
      if (r.effect == SimEffect.respond) s.simSummaryMock(r.mock.statusCode),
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
            // Green only when something really applies: "on" alone changes
            // nothing, and claiming otherwise is what made the page confusing.
            if (on)
              _ActiveBanner(
                text: r.anyActive ? s.simActiveBanner : s.simIdleBanner,
                live: r.anyActive,
              ),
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
                    _buildEffect(s, t, r),
                    const DevtoolsDivider(),
                    _buildDelay(s, t, r),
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
          // Offline fails before any wait, so say so rather than let someone
          // set a latency that is quietly thrown away.
          if (r.delay.enabled && r.effect == SimEffect.fail && r.offline) ...[
            Text(
              s.simDelayIgnored,
              key: const ValueKey<String>('devtools_sim_delay_ignored'),
              style: t.label.copyWith(color: t.warning),
            ),
            SizedBox(height: t.spacing.xs),
          ],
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

  /// The one thing that happens to a request. A single choice, because the
  /// engine only ever applies one: offering four switches let a tester arm two
  /// and watch the lower one be silently ignored.
  Widget _buildEffect(DevtoolsStrings s, DevtoolsTheme t, SimRules r) {
    final effect = r.effect;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
          child: Text(s.simEffectTitle, style: t.label.copyWith(color: t.textMuted)),
        ),
        for (final e in SimEffect.values)
          _ChoiceRow(
            key: ValueKey<String>('devtools_sim_effect_${e.name}'),
            selected: effect == e,
            title: switch (e) {
              SimEffect.passThrough => s.simPassThrough,
              SimEffect.fail => s.simFail,
              SimEffect.respond => s.simRespond,
            },
            subtitle: switch (e) {
              SimEffect.passThrough => s.simPassThroughHint,
              SimEffect.fail => s.simFailHint,
              SimEffect.respond => s.simRespondHint,
            },
            onTap: () => _set(r.withEffect(e)),
          ),
        // Only the chosen effect shows its settings, so nothing on screen is
        // configurable yet inert.
        if (effect == SimEffect.fail) _buildFailure(s, t, r),
        if (effect == SimEffect.respond) _buildResponse(s, t, r),
      ],
    );
  }

  Widget _buildFailure(DevtoolsStrings s, DevtoolsTheme t, SimRules r) {
    final current = r.failure;
    return _section(t, [
      SizedBox(height: t.spacing.xs),
      Wrap(
        spacing: t.spacing.xs,
        runSpacing: t.spacing.xs,
        children: [
          for (final f in SimFailure.values)
            DevtoolsFilterChip(
              key: ValueKey<String>('devtools_sim_failure_${f.name}'),
              label: _failureLabel(s, f),
              selected: current == f,
              color: t.error,
              onSelected: (_) => _set(r.withFailure(f)),
            ),
        ],
      ),
    ]);
  }

  String _failureLabel(DevtoolsStrings s, SimFailure f) => switch (f) {
    SimFailure.offline => s.simOffline,
    SimFailure.connectionTimeout => s.simErrorKindLabel(SimErrorKind.connectionTimeout),
    SimFailure.receiveTimeout => s.simErrorKindLabel(SimErrorKind.receiveTimeout),
    SimFailure.connectionRefused => s.simErrorKindLabel(SimErrorKind.connectionRefused),
    SimFailure.noRoute => s.simErrorKindLabel(SimErrorKind.noRoute),
  };

  /// Status, headers and body of the answer. One editor for every status: a
  /// forced 500 and a mocked 200 were always the same thing.
  Widget _buildResponse(DevtoolsStrings s, DevtoolsTheme t, SimRules r) {
    return _section(t, [
      SizedBox(height: t.spacing.xs),
      Wrap(
        spacing: t.spacing.xs,
        runSpacing: t.spacing.xs,
        children: [
          for (final code in _statusPresets)
            DevtoolsFilterChip(
              key: ValueKey<String>('devtools_sim_status_$code'),
              label: '$code',
              selected: r.mock.statusCode == code,
              color: t.statusColor(code),
              onSelected: (_) {
                _mockStatusCtrl.text = '$code';
                setState(() => _mockStatusError = null);
                _set(r.copyWith(mock: r.mock.copyWith(statusCode: code)));
              },
            ),
        ],
      ),
      SizedBox(height: t.spacing.sm),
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
    ]);
  }
}

/// Statuses offered as chips. Unlike the old "force error" list this includes
/// the successful ones, because answering with a 200 is the same feature.
const List<int> _statusPresets = <int>[200, 201, 204, 400, 401, 403, 404, 429, 500, 502, 503];

/// One line of a single-choice list.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    super.key,
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return DevtoolsListRow(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
            size: t.sizes.iconMd,
            color: selected ? t.accent : t.textMuted,
          ),
          SizedBox(width: t.spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.body.copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w400),
                ),
                Text(subtitle, style: t.label.copyWith(color: t.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Prominent "simulation is on" strip: same green as the Xray active dot.
class _ActiveBanner extends StatelessWidget {
  const _ActiveBanner({required this.text, required this.live});

  final String text;

  /// Whether anything is really being changed. Green says yes; the master
  /// switch alone does not, so it reads muted until a rule applies.
  final bool live;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final tone = live ? t.success : t.textMuted;
    return Container(
      key: const ValueKey<String>('devtools_sim_banner'),
      margin: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs),
      padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(t.radius.md),
        border: Border.all(color: tone),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
          ),
          SizedBox(width: t.spacing.sm),
          Expanded(
            child: Text(
              text,
              style: t.label.copyWith(color: tone, fontWeight: FontWeight.w700),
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
