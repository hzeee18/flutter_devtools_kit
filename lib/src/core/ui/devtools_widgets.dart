import 'package:flutter/material.dart';

import '../devtools_theme.dart';

/// Hairline divider in the theme border color.
class DevtoolsDivider extends StatelessWidget {
  const DevtoolsDivider({super.key, this.indent = 0});

  final double indent;

  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    margin: EdgeInsets.only(left: indent),
    color: DevtoolsTheme.of(context).border,
  );
}

/// Bar above a list: search / filters / actions on a surface strip.
class DevtoolsToolbar extends StatelessWidget {
  const DevtoolsToolbar({super.key, required this.children, this.bordered = true});

  final List<Widget> children;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surface,
        border: bordered ? Border(bottom: BorderSide(color: t.border)) : null,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) SizedBox(height: t.spacing.sm),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Icon button with the kit's fixed icon size and hit target.
class DevtoolsIconButton extends StatelessWidget {
  const DevtoolsIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.selected = false,
    this.selectedIcon,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: t.sizes.iconMd,
      color: selected ? t.accent : t.textSecondary,
      visualDensity: VisualDensity.compact,
      icon: Icon(selected ? (selectedIcon ?? icon) : icon),
    );
  }
}

/// Search field: surface fill, border, monospace input text.
class DevtoolsSearchField extends StatelessWidget {
  const DevtoolsSearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
    this.onSubmitted,
    this.icon = Icons.search,
  });

  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextEditingController? controller;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return SizedBox(
      height: t.sizes.fieldHeight,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: t.body.copyWith(fontSize: 13),
        cursorColor: t.accent,
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: t.label.copyWith(color: t.textMuted, fontSize: 13),
          prefixIcon: Icon(icon, size: t.sizes.iconMd, color: t.textMuted),
        ),
      ),
    );
  }
}

/// Selectable filter chip. [color] tints the selected state (e.g. log level).
class DevtoolsFilterChip extends StatelessWidget {
  const DevtoolsFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.color,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final c = color ?? t.accent;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.withValues(alpha: 0.16) : t.surfaceVariant,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.radius.pill),
          side: BorderSide(color: selected ? c : t.border),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => onSelected(!selected),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.xs + 2),
            child: Text(label, style: t.label.copyWith(color: selected ? c : t.textSecondary)),
          ),
        ),
      ),
    );
  }
}

/// Small rounded label: status codes, log tags, id types.
class DevtoolsPill extends StatelessWidget {
  const DevtoolsPill({
    super.key,
    required this.text,
    required this.color,
    this.solid = false,
    this.mono = false,
    this.minWidth,
    this.fontSize,
  });

  final String text;
  final Color color;

  /// Solid fill with `onSolid` text, otherwise tinted fill with colored text.
  final bool solid;
  final bool mono;
  final double? minWidth;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final base = mono ? t.code : t.label;
    return Container(
      constraints: BoxConstraints(minWidth: minWidth ?? 0),
      padding: EdgeInsets.symmetric(horizontal: t.spacing.sm - 2, vertical: 2),
      alignment: minWidth == null ? null : Alignment.center,
      decoration: BoxDecoration(
        color: solid ? color : color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(t.radius.sm),
        border: Border.all(color: solid ? color : color.withValues(alpha: 0.6)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: base.copyWith(
          color: solid ? t.onSolid : color,
          fontSize: fontSize ?? 11,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
    );
  }
}

/// Tappable list row with the kit's padding and minimum height.
class DevtoolsListRow extends StatelessWidget {
  const DevtoolsListRow({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.leading,
    this.trailing,
  });

  final Widget child;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      splashFactory: NoSplash.splashFactory,
      highlightColor: t.textPrimary.withValues(alpha: 0.08),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: t.sizes.rowMinHeight),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.spacing.md, vertical: t.spacing.sm),
          child: Row(
            children: [
              if (leading != null) ...[leading!, SizedBox(width: t.spacing.md)],
              Expanded(child: child),
              if (trailing != null) ...[SizedBox(width: t.spacing.sm), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Uppercase-free section title with an optional trailing widget.
class DevtoolsSectionHeader extends StatelessWidget {
  const DevtoolsSectionHeader({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Padding(
      padding: EdgeInsets.only(top: t.spacing.sm, bottom: t.spacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.label.copyWith(color: t.textPrimary, fontWeight: FontWeight.w700),
                ),
                if (subtitle != null) Text(subtitle!, style: t.label.copyWith(color: t.textMuted)),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Centered "nothing here" message.
class DevtoolsEmptyState extends StatelessWidget {
  const DevtoolsEmptyState({super.key, required this.message, this.icon = Icons.inbox_outlined});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.spacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: t.sizes.iconLg * 1.5, color: t.textMuted),
            SizedBox(height: t.spacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: t.body.copyWith(color: t.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Label on the left, value (monospace by default) on the right.
class DevtoolsKeyValueRow extends StatelessWidget {
  const DevtoolsKeyValueRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.labelWidth = 96,
    this.bold = false,
    this.mono = true,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final double labelWidth;
  final bool bold;

  /// Monospace for code-like values (URLs, ids); false for plain text values
  /// such as durations or sizes.
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final base = mono ? t.code : t.body.copyWith(fontSize: t.typeScale.code.size);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.spacing.xs + 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(label, style: t.label.copyWith(color: t.textMuted)),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: base.copyWith(
                color: valueColor ?? t.textPrimary,
                fontWeight: bold ? FontWeight.w700 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Switch row used by Logs and Xray: title, hint, themed switch.
class DevtoolsSwitchRow extends StatelessWidget {
  const DevtoolsSwitchRow({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    return SwitchListTile(
      dense: true,
      value: value,
      onChanged: onChanged,
      activeThumbColor: t.onAccent,
      activeTrackColor: t.accent,
      contentPadding: EdgeInsets.symmetric(horizontal: t.spacing.md),
      title: Text(title, style: t.body),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: t.label.copyWith(color: t.textMuted)),
    );
  }
}
