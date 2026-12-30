import 'package:flutter/material.dart';

import '../../../core/devtools_strings.dart';
import '../../../core/devtools_theme.dart';
import '../../../core/ui/ui.dart';
import '../network_sim_store.dart';
import '../sim_rules.dart';
import '../sim_endpoint.dart';
import 'sim_effect_editor.dart';
import 'sim_rule_editor.dart';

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
  NetworkSimStore get _store => widget.store;
  SimRules get _rules => _store.rules;

  /// Bumped by Reset so the effect editor is rebuilt from scratch: its text
  /// fields are seeded once, and a reset has to reach them.
  int _resetToken = 0;

  void _resetAll() {
    _store.reset();
    setState(() => _resetToken++);
  }

  String _summary(DevtoolsStrings s) {
    if (!_store.enabled) return s.simSummaryOff;
    final r = _rules;
    final armed = _store.endpointRules.where((e) => e.enabled && e.rules.anyActive).length;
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
    // Endpoint rules alter requests too; a summary that ignored them claimed
    // nothing was happening while a rule was busy mocking.
    final all = <String>[if (armed > 0) s.simSummaryRules(armed), ...parts];
    return all.isEmpty ? s.simSummaryNone : all.join('  ·  ');
  }

  Future<void> _addRule() async {
    final rule = await showSimRuleEditor(context);
    if (rule != null) _store.addEndpointRule(rule);
  }

  Future<void> _editRule(int index) async {
    final rule = await showSimRuleEditor(context, initial: _store.endpointRules[index]);
    if (rule != null) _store.updateEndpointRule(index, rule);
  }

  /// The rules, in the order they are tried. Order is the whole semantics here,
  /// so it is shown as a list with explicit move buttons rather than anything
  /// that hides which one comes first.
  Widget _buildRules(DevtoolsStrings s, DevtoolsTheme t) {
    final rules = _store.endpointRules;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(s.simRulesTitle, style: t.body.copyWith(fontWeight: FontWeight.w700)),
              ),
              TextButton.icon(
                key: const ValueKey<String>('devtools_sim_add_rule'),
                onPressed: _addRule,
                icon: Icon(Icons.add, size: t.sizes.iconMd),
                label: Text(s.simAddRule),
              ),
            ],
          ),
        ),
        if (rules.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(t.spacing.md, 0, t.spacing.md, t.spacing.sm),
            child: Text(s.simRulesEmpty, style: t.label.copyWith(color: t.textMuted)),
          ),
        for (var i = 0; i < rules.length; i++) _ruleRow(s, t, rules, i),
      ],
    );
  }

  Widget _ruleRow(DevtoolsStrings s, DevtoolsTheme t, List<SimEndpointRule> rules, int i) {
    final rule = rules[i];
    return DevtoolsListRow(
      key: ValueKey<String>('devtools_sim_rule_row_$i'),
      onTap: () => _editRule(i),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${rule.matcher.method} ${rule.matcher.pattern}', style: t.code),
                Text(_ruleSummary(s, rule), style: t.label.copyWith(color: t.textMuted)),
              ],
            ),
          ),
          DevtoolsIconButton(
            key: ValueKey<String>('devtools_sim_rule_up_$i'),
            tooltip: s.simRuleMoveUp,
            icon: Icons.arrow_upward,
            onPressed: i == 0 ? null : () => _store.moveEndpointRule(i, i - 1),
          ),
          DevtoolsIconButton(
            key: ValueKey<String>('devtools_sim_rule_down_$i'),
            tooltip: s.simRuleMoveDown,
            icon: Icons.arrow_downward,
            onPressed: i == rules.length - 1 ? null : () => _store.moveEndpointRule(i, i + 1),
          ),
          DevtoolsIconButton(
            key: ValueKey<String>('devtools_sim_rule_delete_$i'),
            tooltip: s.simRuleDelete,
            icon: Icons.delete_outline,
            onPressed: () => _store.removeEndpointRule(i),
          ),
          Switch(
            key: ValueKey<String>('devtools_sim_rule_switch_$i'),
            value: rule.enabled,
            onChanged: (v) => _store.updateEndpointRule(i, rule.copyWith(enabled: v)),
          ),
        ],
      ),
    );
  }

  /// One line saying what the rule does, so the list is readable without
  /// opening every row.
  String _ruleSummary(DevtoolsStrings s, SimEndpointRule rule) {
    final r = rule.rules;
    final parts = <String>[
      if (r.delay.enabled && !(r.effect == SimEffect.fail && r.offline))
        s.simSummaryDelay(r.delay.delay.inMilliseconds, r.delay.jitter.inMilliseconds),
      if (r.effect == SimEffect.fail)
        if (r.failure == SimFailure.offline)
          s.simSummaryOffline
        else
          s.simSummaryError(r.error.kind, r.error.statusCode)
      else if (r.effect == SimEffect.respond)
        s.simSummaryMock(r.mock.statusCode),
    ];
    return parts.isEmpty ? s.simPassThrough : parts.join('  ·  ');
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
                text: _store.anyActive ? s.simActiveBanner : s.simIdleBanner,
                live: _store.anyActive,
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
                    _buildRules(s, t),
                    const DevtoolsDivider(),
                    Padding(
                      padding: EdgeInsets.fromLTRB(t.spacing.md, t.spacing.sm, t.spacing.md, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.simGlobalTitle,
                            style: t.body.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(s.simGlobalHint, style: t.label.copyWith(color: t.textMuted)),
                        ],
                      ),
                    ),
                    SimEffectEditor(
                      key: ValueKey<String>('devtools_sim_global_$_resetToken'),
                      rules: r,
                      onChanged: _store.update,
                    ),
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
}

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
