import 'package:flutter/material.dart';

import '../../../core/devtools_strings.dart';
import '../../../core/devtools_theme.dart';
import '../../../core/ui/ui.dart';
import '../sim_endpoint.dart';
import 'sim_effect_editor.dart';

/// Creates or edits one endpoint rule.
///
/// [initial] edits an existing rule; [suggestedPattern] and [suggestedMethod]
/// start a new one already filled in from a request that was seen, which is
/// the way rules are meant to be created — typing a pattern from scratch on a
/// phone keyboard is the fallback.
///
/// Returns the rule, or null when cancelled.
Future<SimEndpointRule?> showSimRuleEditor(
  BuildContext context, {
  SimEndpointRule? initial,
  String? suggestedPattern,
  String? suggestedMethod,
}) => showDialog<SimEndpointRule>(
  context: context,
  builder: (_) => _SimRuleDialog(
    initial: initial,
    suggestedPattern: suggestedPattern,
    suggestedMethod: suggestedMethod,
  ),
);

class _SimRuleDialog extends StatefulWidget {
  const _SimRuleDialog({this.initial, this.suggestedPattern, this.suggestedMethod});

  final SimEndpointRule? initial;
  final String? suggestedPattern;
  final String? suggestedMethod;

  @override
  State<_SimRuleDialog> createState() => _SimRuleDialogState();
}

class _SimRuleDialogState extends State<_SimRuleDialog> {
  late final TextEditingController _pattern = TextEditingController(
    text: widget.initial?.matcher.pattern ?? widget.suggestedPattern ?? '',
  );
  late String _method =
      widget.initial?.matcher.method ?? widget.suggestedMethod ?? SimMatcher.anyMethod;

  /// Offered as a dropdown beside the pattern: one tap, no typing, and which
  /// one is active is visible instead of hidden in a text field holding `*`.
  static const List<String> _commonMethods = <String>[
    SimMatcher.anyMethod,
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
  ];

  /// The common verbs plus whatever this rule already uses. A request can carry
  /// any method — HEAD for a size check, OPTIONS for a preflight — and a
  /// DropdownButton whose value is missing from its items throws, which would
  /// red-screen the very flow this editor exists for.
  List<String> get _methods =>
      _commonMethods.contains(_method) ? _commonMethods : <String>[..._commonMethods, _method];
  late SimEndpointRule _rule =
      widget.initial ??
      SimEndpointRule(
        matcher: SimMatcher(
          method: widget.suggestedMethod ?? SimMatcher.anyMethod,
          pattern: widget.suggestedPattern ?? '',
        ),
      );

  /// A half-typed rule must not be saveable: a blank pattern matches nothing,
  /// so saving one would add a row that can never fire.
  bool get _canSave => _pattern.text.trim().isNotEmpty;

  @override
  void dispose() {
    _pattern.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop(
      _rule.copyWith(
        matcher: SimMatcher(method: _method, pattern: _pattern.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    return AlertDialog(
      key: const ValueKey<String>('devtools_sim_rule_dialog'),
      backgroundColor: t.surface,
      title: Text(s.simRuleTitle, style: t.title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 108,
                    child: InputDecorator(
                      decoration: InputDecoration(labelText: s.simRuleMethod),
                      child: DropdownButton<String>(
                        key: const ValueKey<String>('devtools_sim_rule_method'),
                        value: _method,
                        isExpanded: true,
                        isDense: true,
                        underline: const SizedBox.shrink(),
                        dropdownColor: t.surfaceVariant,
                        style: t.code.copyWith(color: t.textPrimary),
                        iconEnabledColor: t.textSecondary,
                        items: [
                          for (final m in _methods)
                            DropdownMenuItem<String>(
                              key: ValueKey<String>(
                                'devtools_sim_method_${m == SimMatcher.anyMethod ? 'any' : m}',
                              ),
                              value: m,
                              child: Text(m == SimMatcher.anyMethod ? s.simMethodAny : m),
                            ),
                        ],
                        onChanged: (v) => setState(() => _method = v ?? SimMatcher.anyMethod),
                      ),
                    ),
                  ),
                  SizedBox(width: t.spacing.sm),
                  Expanded(
                    child: TextField(
                      key: const ValueKey<String>('devtools_sim_rule_pattern'),
                      controller: _pattern,
                      autofocus: true,
                      autocorrect: false,
                      style: t.code,
                      decoration: InputDecoration(labelText: s.simRulePattern),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.spacing.xs),
              Text(s.simRulePatternHint, style: t.label.copyWith(color: t.textMuted)),
              const DevtoolsDivider(),
              SimEffectEditor(
                rules: _rule.rules,
                onChanged: (next) => setState(() => _rule = _rule.copyWith(rules: next)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey<String>('devtools_sim_rule_cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.simRuleCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('devtools_sim_rule_save'),
          onPressed: _canSave ? _save : null,
          child: Text(s.simRuleSave),
        ),
      ],
    );
  }
}
