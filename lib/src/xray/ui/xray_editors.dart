import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;

import '../../core/devtools_strings.dart';
import '../../core/devtools_theme.dart';
import '../core/xray_id_rules.dart';
import '../core/xray_naming.dart';
import '../xray_controller.dart';
import '../xray_models.dart';

String _problemText(DevtoolsStrings s, XrayIdProblem p) => switch (p) {
  XrayIdProblem.empty => s.xrayIdEmpty,
  XrayIdProblem.whitespace => s.xrayIdSpaces,
  XrayIdProblem.uppercase => s.xrayIdUppercase,
  XrayIdProblem.leadingDigit => s.xrayIdLeadingDigit,
  XrayIdProblem.invalidChars => s.xrayIdInvalidChars,
  XrayIdProblem.underscores => s.xrayIdUnderscores,
  XrayIdProblem.tooLong => s.xrayIdTooLong,
};

/// Opens the custom id editor for [node].
Future<void> showXrayRenameDialog(
  BuildContext context, {
  required XrayController controller,
  required XrayNode node,
}) => showDialog<void>(
  context: context,
  builder: (_) => XrayRenameDialog(controller: controller, node: node),
);

/// Dialog to type a custom id. Validates as you type (snake_case, no spaces, no
/// leading digit), warns on a clash, and offers "reset to suggested".
class XrayRenameDialog extends StatefulWidget {
  const XrayRenameDialog({
    super.key,
    required this.controller,
    required this.node,
  });

  final XrayController controller;
  final XrayNode node;

  @override
  State<XrayRenameDialog> createState() => _XrayRenameDialogState();
}

class _XrayRenameDialogState extends State<XrayRenameDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.node.primaryId,
  );

  XrayIdCheck get _check =>
      widget.controller.checkCustomId(widget.node, _text.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final check = widget.controller.setCustomId(widget.node, _text.text);
    if (check.isValid) Navigator.of(context).pop();
  }

  void _reset() {
    widget.controller.resetCustomId(widget.node);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final check = _check;
    final problem = check.problem;
    final Color tone = problem != null
        ? t.error
        : (check.clash ? t.warning : t.success);
    final String message = problem != null
        ? _problemText(s, problem)
        : (check.clash ? s.xrayIdClash : s.xrayIdValid);
    return AlertDialog(
      key: const ValueKey<String>('devtools_xray_rename_dialog'),
      backgroundColor: t.surface,
      title: Text(s.xrayRenameTitle, style: t.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey<String>('devtools_xray_rename_field'),
            controller: _text,
            autofocus: true,
            // `autocorrect: false` is what keeps snake_case from being rewritten.
            // `enableSuggestions: false` is deliberately NOT set: it makes Flutter
            // ask Android for NO_SUGGESTIONS, and Gboard then swallows backspace
            // in this field (flutter#107969). Suggestions only apply when tapped,
            // so leaving them on costs nothing here.
            autocorrect: false,
            inputFormatters: const <TextInputFormatter>[],
            style: t.code,
            decoration: InputDecoration(labelText: s.xrayRenameField),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
          ),
          SizedBox(height: t.spacing.sm),
          Text(
            message,
            key: const ValueKey<String>('devtools_xray_rename_message'),
            style: t.label.copyWith(color: tone),
          ),
          SizedBox(height: t.spacing.xs),
          Text(
            '${s.xraySuggested}: ${widget.node.suggestedId}',
            style: t.code.copyWith(color: t.textMuted, fontSize: 11),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey<String>('devtools_xray_rename_reset'),
          onPressed: _reset,
          child: Text(s.xrayRenameReset),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.xrayRenameCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('devtools_xray_rename_save'),
          onPressed: check.isValid ? _save : null,
          child: Text(s.xrayRenameSave),
        ),
      ],
    );
  }
}

/// Opens the naming template editor.
Future<void> showXrayNamingDialog(
  BuildContext context, {
  required XrayController controller,
}) => showDialog<void>(
  context: context,
  builder: (_) => XrayNamingDialog(controller: controller),
);

/// Dialog to change the global naming template with a live preview on a real
/// row. Ids renamed by hand are never touched.
class XrayNamingDialog extends StatefulWidget {
  const XrayNamingDialog({super.key, required this.controller});

  final XrayController controller;

  @override
  State<XrayNamingDialog> createState() => _XrayNamingDialogState();
}

class _XrayNamingDialogState extends State<XrayNamingDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.controller.namingTemplate,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  XrayNode? get _sample {
    final nodes = widget.controller.visibleNodes.where(
      (n) => !n.hasId && !n.covered,
    );
    return nodes.firstOrNull ?? widget.controller.result.nodes.firstOrNull;
  }

  void _insert(String placeholder) {
    final sel = _text.selection;
    final at = sel.isValid ? sel.end : _text.text.length;
    final v = _text.text;
    final next = v.replaceRange(at, at, placeholder);
    _text.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: at + placeholder.length),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final unknown = XrayNaming.unknownPlaceholders(_text.text);
    final sample = _sample;
    final preview = sample == null
        ? null
        : XrayNaming.buildId(
            screen: sample.screenName,
            widgetType: sample.widgetType,
            label: sample.label,
            index: sample.index,
            template: _text.text,
          );
    return AlertDialog(
      key: const ValueKey<String>('devtools_xray_naming_dialog'),
      backgroundColor: t.surface,
      title: Text(s.xrayNamingTitle, style: t.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey<String>('devtools_xray_naming_field'),
              controller: _text,
              autocorrect:
                  false, // see the rename field: no enableSuggestions here
              style: t.code,
              decoration: InputDecoration(labelText: s.xrayNamingField),
              onChanged: (_) => setState(() {}),
            ),
            SizedBox(height: t.spacing.sm),
            Wrap(
              spacing: t.spacing.xs,
              runSpacing: t.spacing.xs,
              children: [
                for (final p in XrayNaming.placeholders)
                  ActionChip(
                    label: Text(p, style: t.code.copyWith(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _insert(p),
                  ),
              ],
            ),
            if (unknown.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: t.spacing.sm),
                child: Text(
                  '${s.xrayNamingUnknown}: ${unknown.join(' ')}',
                  key: const ValueKey<String>('devtools_xray_naming_unknown'),
                  style: t.label.copyWith(color: t.warning),
                ),
              ),
            SizedBox(height: t.spacing.md),
            Text(
              s.xrayNamingPreview,
              style: t.label.copyWith(color: t.textMuted),
            ),
            if (sample != null && preview != null) ...[
              Text(
                preview,
                key: const ValueKey<String>('devtools_xray_naming_preview'),
                style: t.code.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                '${sample.widgetType}${sample.label != null ? '  -  ${sample.label}' : ''}',
                style: t.label.copyWith(color: t.textMuted),
              ),
            ] else
              Text(
                s.xrayNamingPreviewNone,
                style: t.label.copyWith(color: t.textMuted),
              ),
            SizedBox(height: t.spacing.sm),
            Text(
              s.xrayNamingKeeps,
              style: t.label.copyWith(color: t.textMuted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey<String>('devtools_xray_naming_reset'),
          onPressed: () {
            widget.controller.resetNamingTemplate();
            Navigator.of(context).pop();
          },
          child: Text(s.xrayNamingReset),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.xrayRenameCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('devtools_xray_naming_apply'),
          onPressed: () {
            widget.controller.setNamingTemplate(_text.text);
            Navigator.of(context).pop();
          },
          child: Text(s.xrayNamingApply),
        ),
      ],
    );
  }
}
