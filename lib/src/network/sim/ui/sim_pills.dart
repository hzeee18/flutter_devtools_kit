import 'package:flutter/material.dart';

import '../../../core/devtools_strings.dart';
import '../../../core/devtools_theme.dart';
import '../../../core/ui/ui.dart';
import '../sim_plan.dart';

/// "SIM ..." pills for a simulated request: which rule applied (delayed,
/// forced status / error, offline, mocked). The colour is the theme's
/// `special`, never the red / green of real results.
class SimPills extends StatelessWidget {
  const SimPills({super.key, required this.simulation});

  final NetworkSimulation simulation;

  /// The pill texts, in order (also used by tests and the detail page).
  static List<String> labels(DevtoolsStrings s, NetworkSimulation sim) {
    final outcome = s.simOutcomeLabel(sim.outcome, sim.statusCode);
    final delay = sim.delay;
    return <String>[
      if (outcome.isNotEmpty) '${s.simBadge} $outcome',
      if (delay != null) '${s.simBadge} ${s.simDelayed(delay.inMilliseconds)}',
      if (sim.pattern != null) '${s.simBadge} ${s.simMatched(sim.pattern!)}',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return Wrap(
      spacing: t.spacing.xs,
      runSpacing: 2,
      children: [
        for (final text in labels(s, simulation))
          DevtoolsPill(text: text, color: t.special, solid: true, fontSize: 10),
      ],
    );
  }
}
