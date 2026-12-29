import 'package:flutter/material.dart';

import '../devtools_strings.dart';
import '../devtools_theme.dart';

/// The one AppBar of the kit: same height, title style, back icon and action
/// sizing on every tool page and nested page. Built on a real [AppBar].
///
/// Pass [onBack] for the root page of a tool (closes the tool). Without it a
/// back button is shown automatically when the route can be popped.
class DevtoolsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const DevtoolsAppBar({
    super.key,
    this.title,
    this.titleWidget,
    this.onBack,
    this.backKey,
    this.actions = const <Widget>[],
    this.bottom,
  });

  final String? title;
  final Widget? titleWidget;
  final VoidCallback? onBack;
  final Key? backKey;
  final List<Widget> actions;

  /// Optional bottom (e.g. a TabBar).
  final PreferredSizeWidget? bottom;

  /// Toolbar height, identical on every page.
  static const double height = 48;

  @override
  Size get preferredSize => Size.fromHeight(height + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final t = DevtoolsTheme.of(context);
    final s = DevtoolsStrings.of(context);
    final canPop = onBack == null && (ModalRoute.of(context)?.canPop ?? false);
    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: height,
      backgroundColor: t.surface,
      foregroundColor: t.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: onBack != null || canPop ? 0 : t.spacing.lg,
      shape: Border(bottom: BorderSide(color: t.border)),
      leading: onBack != null || canPop
          ? IconButton(
              key: backKey,
              tooltip: s.close,
              iconSize: t.sizes.iconLg,
              color: t.textPrimary,
              icon: const Icon(Icons.arrow_back),
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
            )
          : null,
      title: DefaultTextStyle(
        style: t.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        child: titleWidget ?? Text(title ?? ''),
      ),
      actions: [
        ...actions,
        SizedBox(width: t.spacing.xs),
      ],
      bottom: bottom,
    );
  }
}
