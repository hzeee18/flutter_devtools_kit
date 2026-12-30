import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../devtools.dart';
import '../devtools_strings.dart';
import '../devtools_theme.dart';
import '../value_formatter.dart';
import 'devtools_widgets.dart';

/// Style of the trailing `// Type` hint: UI font, italic, muted, small.
TextStyle devtoolsTypeHintStyle(DevtoolsTheme t) =>
    t.label.copyWith(color: t.textMuted, fontStyle: FontStyle.italic, fontSize: 11);

/// Whether type hints should be shown: [forced] wins, else the runtime
/// switch (`Devtools.valueTypes`, initialised by `DevtoolsConfig.showValueTypes`).
class _TypesBuilder extends StatelessWidget {
  const _TypesBuilder({required this.forced, required this.builder});

  final bool? forced;
  final Widget Function(BuildContext context, bool show) builder;

  @override
  Widget build(BuildContext context) {
    final o = forced;
    if (o != null) return builder(context, o);
    return ValueListenableBuilder<bool>(
      valueListenable: Devtools.valueTypes,
      builder: (context, on, _) => builder(context, on),
    );
  }
}

/// A [FormattedValue] as monospace lines, each with a trailing italic
/// `// Type` hint (when types are on). Values stay monospace, hints use the UI
/// font. Selection copies the visible text; the copy buttons of the tools copy
/// `FormattedValue.text`, which never has hints. Also explains values whose
/// `toString()` is the useless default.
class DevtoolsValueView extends StatelessWidget {
  const DevtoolsValueView({super.key, required this.value, this.showTypes, this.color});

  final FormattedValue value;

  /// Forces hints on / off. `null` follows `Devtools.valueTypes`.
  final bool? showTypes;

  /// Value color (defaults to the primary text color).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final s = DevtoolsStrings.of(context);
    return _TypesBuilder(
      forced: showTypes,
      builder: (context, show) {
        final lines = value.lines.isEmpty ? [TypedLine(value.text, value.typeLabel)] : value.lines;
        final mono = t.code.copyWith(color: color ?? t.textPrimary);
        // Align the hints in one column (capped, so long lines do not push
        // them away); the hint wraps with the text on narrow screens.
        final longest = lines.fold<int>(0, (m, l) => math.max(m, l.text.length));
        final column = math.min(longest, 44) + 3;
        final spans = <InlineSpan>[];
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i];
          final hint = show && l.type != null;
          spans.add(TextSpan(text: hint ? l.text.padRight(column) : l.text, style: mono));
          if (hint) {
            spans.add(TextSpan(text: '// ${l.type}', style: devtoolsTypeHintStyle(t)));
          }
          if (i < lines.length - 1) spans.add(TextSpan(text: '\n', style: mono));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText.rich(TextSpan(style: t.label, children: spans)),
            for (final type in value.opaqueTypes.take(3))
              Padding(
                padding: EdgeInsets.only(top: t.spacing.xs),
                child: Text(
                  s.valueOpaqueHint(type),
                  key: const ValueKey<String>('devtools_value_opaque_hint'),
                  style: t.label.copyWith(color: t.warning),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// `key: value   // Type` on one wrapping line: key in the info color,
/// both in monospace, the hint in the UI font.
class DevtoolsTypedRow extends StatelessWidget {
  const DevtoolsTypedRow({
    super.key,
    required this.keyText,
    required this.valueText,
    this.type,
    this.showTypes,
  });

  final String keyText;
  final String valueText;

  /// Type label of the value (`null` = no hint).
  final String? type;
  final bool? showTypes;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final mono = t.code;
    return _TypesBuilder(
      forced: showTypes,
      builder: (context, show) => SelectableText.rich(
        TextSpan(
          style: t.label,
          children: [
            TextSpan(
              text: '$keyText: ',
              style: mono.copyWith(fontWeight: FontWeight.w700, color: t.info),
            ),
            TextSpan(text: valueText, style: mono),
            if (show && type != null)
              TextSpan(text: '   // $type', style: devtoolsTypeHintStyle(t)),
          ],
        ),
      ),
    );
  }
}

/// App bar action that shows / hides the `// Type` hints for every tool.
class DevtoolsTypesToggle extends StatelessWidget {
  const DevtoolsTypesToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: Devtools.valueTypes,
      builder: (context, on, _) => DevtoolsIconButton(
        tooltip: on ? s.valueTypesHide : s.valueTypesShow,
        icon: Icons.data_object,
        selected: on,
        onPressed: () => Devtools.valueTypes.value = !on,
      ),
    );
  }
}
