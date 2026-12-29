import 'package:db_lens/db_lens.dart';
import 'package:flutter/material.dart';

import '../core/devtools_theme.dart';

/// Single place that decides how the DB page talks to db_lens: which config
/// and which [DbLensThemeData] it uses.
///
/// db_lens 1.4+ themes its browser page, nested pages, SQL console, dialogs and
/// snackbars through `DbLensConfig.theme`. The palette is derived from the
/// active [DevtoolsTheme]. `locale` / `strings` are deliberately not passed, so
/// db_lens keeps following the ambient / device language.
class DbLensBridge {
  const DbLensBridge._();

  /// db_lens palette derived from the devtools tokens (dark or light).
  static DbLensThemeData themeFor(DevtoolsTheme t) {
    Color tint(Color c) => Color.alphaBlend(c.withValues(alpha: 0.16), t.surface);
    return DbLensThemeData(
      bg: t.background,
      surface: t.surface,
      border: t.border,
      textPrimary: t.textPrimary,
      textSecondary: t.textSecondary,
      textMuted: t.textMuted,
      accent: t.accent,
      accentSoft: tint(t.accent),
      syntaxNull: t.textMuted,
      syntaxString: t.success,
      syntaxNumber: t.warning,
      syntaxBool: t.info,
      syntaxDefault: t.textPrimary,
      diffAdded: t.success,
      diffRemoved: t.error,
      diffChanged: t.warning,
      primary: t.accent,
      primarySoft: tint(t.accent),
      primaryStrong: t.accent,
      onPrimary: t.onAccent,
      danger: t.error,
      dangerStrong: t.error,
      dangerSoft: tint(t.error),
      headerBg: t.surfaceVariant,
      snackbarBg: t.surfaceVariant,
      onSnackbar: t.textPrimary,
      editorBg: t.background,
      editorFg: t.textPrimary,
      editorSubtle: t.textMuted,
      editorBorder: t.border,
      editorAccent: t.info,
      editorGreen: t.success,
      editorChip: t.surfaceVariant,
      editorChipBorder: t.border,
    );
  }

  /// db_lens config used by the DB page: only the theme is set.
  static DbLensConfig config(DevtoolsTheme t) => DbLensConfig(theme: themeFor(t));

  /// Opens the db_lens full-page browser. The kit already applied the release
  /// guard, hence `allowInRelease: true`.
  static Future<void> openBrowser(BuildContext context) {
    return DbLens.openBrowser(
      context,
      allowInRelease: true,
      config: config(DevtoolsTheme.of(context)),
    );
  }
}
