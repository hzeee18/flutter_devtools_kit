import 'package:flutter/material.dart';

import '../../../core/devtools_strings.dart';
import '../../../core/devtools_theme.dart';
import '../../../core/ui/ui.dart';
import '../network_sim_store.dart';
import '../sim_rules.dart';
import 'sim_effect_editor.dart';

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
