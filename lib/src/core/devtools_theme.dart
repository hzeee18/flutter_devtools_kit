import 'package:flutter/material.dart';

import '../logs/log_entry.dart';
import 'devtools.dart';

/// One text style of the type scale: explicit size, weight and line height.
@immutable
class DevtoolsTextSpec {
  const DevtoolsTextSpec({
    required this.size,
    required this.weight,
    required this.height,
    this.letterSpacing = 0,
  });

  final double size;
  final FontWeight weight;

  /// Line height as a multiple of [size].
  final double height;
  final double letterSpacing;

  @override
  bool operator ==(Object other) =>
      other is DevtoolsTextSpec &&
      other.size == size &&
      other.weight == weight &&
      other.height == height &&
      other.letterSpacing == letterSpacing;

  @override
  int get hashCode => Object.hash(size, weight, height, letterSpacing);
}

/// Small type scale: title / body / label / code.
@immutable
class DevtoolsTypeScale {
  const DevtoolsTypeScale({
    this.title = const DevtoolsTextSpec(size: 16, weight: FontWeight.w600, height: 1.3),
    this.body = const DevtoolsTextSpec(size: 14, weight: FontWeight.w400, height: 1.4),
    this.label = const DevtoolsTextSpec(size: 12, weight: FontWeight.w500, height: 1.3),
    this.code = const DevtoolsTextSpec(size: 12, weight: FontWeight.w400, height: 1.45),
  });

  final DevtoolsTextSpec title;
  final DevtoolsTextSpec body;
  final DevtoolsTextSpec label;
  final DevtoolsTextSpec code;

  @override
  bool operator ==(Object other) =>
      other is DevtoolsTypeScale &&
      other.title == title &&
      other.body == body &&
      other.label == label &&
      other.code == code;

  @override
  int get hashCode => Object.hash(title, body, label, code);
}

/// Spacing scale (logical pixels).
@immutable
class DevtoolsSpacing {
  const DevtoolsSpacing({this.xs = 4, this.sm = 8, this.md = 12, this.lg = 16, this.xl = 24});

  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;

  @override
  bool operator ==(Object other) =>
      other is DevtoolsSpacing &&
      other.xs == xs &&
      other.sm == sm &&
      other.md == md &&
      other.lg == lg &&
      other.xl == xl;

  @override
  int get hashCode => Object.hash(xs, sm, md, lg, xl);
}

/// Corner radii and icon / row sizes.
@immutable
class DevtoolsRadius {
  const DevtoolsRadius({this.sm = 4, this.md = 8, this.lg = 12, this.pill = 999});

  final double sm;
  final double md;
  final double lg;
  final double pill;

  @override
  bool operator ==(Object other) =>
      other is DevtoolsRadius &&
      other.sm == sm &&
      other.md == md &&
      other.lg == lg &&
      other.pill == pill;

  @override
  int get hashCode => Object.hash(sm, md, lg, pill);
}

/// Fixed component sizes.
@immutable
class DevtoolsSizes {
  const DevtoolsSizes({
    this.iconSm = 16,
    this.iconMd = 20,
    this.iconLg = 24,
    this.rowMinHeight = 52,
    this.fieldHeight = 40,
    this.badgeSize = 20,
  });

  final double iconSm;
  final double iconMd;
  final double iconLg;
  final double rowMinHeight;
  final double fieldHeight;
  final double badgeSize;

  @override
  bool operator ==(Object other) =>
      other is DevtoolsSizes &&
      other.iconSm == iconSm &&
      other.iconMd == iconMd &&
      other.iconLg == iconLg &&
      other.rowMinHeight == rowMinHeight &&
      other.fieldHeight == fieldHeight &&
      other.badgeSize == badgeSize;

  @override
  int get hashCode => Object.hash(iconSm, iconMd, iconLg, rowMinHeight, fieldHeight, badgeSize);
}

/// Design tokens of every devtools screen.
///
/// The default is a dark "debugger" palette (near-black, grey surfaces, one
/// cyan accent). Pass your own through `DevtoolsConfig(theme: ...)`, or derive
/// one from your app with [DevtoolsTheme.fromMaterialTheme] / use
/// [DevtoolsTheme.light].
///
/// Widgets read it with [DevtoolsTheme.of].
@immutable
class DevtoolsTheme {
  const DevtoolsTheme({
    this.background = const Color(0xFF0B0C0E),
    this.surface = const Color(0xFF15171B),
    this.surfaceVariant = const Color(0xFF1E2127),
    this.border = const Color(0xFF2E333B),
    this.textPrimary = const Color(0xFFE6E8EB),
    this.textSecondary = const Color(0xFFA3AAB5),
    this.textMuted = const Color(0xFF8A929E),
    this.accent = const Color(0xFF38BDF8),
    this.onAccent = const Color(0xFF04141F),
    this.onSolid = const Color(0xFF0B0C0E),
    this.success = const Color(0xFF3FB950),
    this.warning = const Color(0xFFD29922),
    this.error = const Color(0xFFF85149),
    this.info = const Color(0xFF58A6FF),
    this.special = const Color(0xFFBC8CFF),
    this.scrim = const Color(0x80000000),
    this.fontFamily = 'monospace',
    this.uiFontFamily,
    this.typeScale = const DevtoolsTypeScale(),
    this.spacing = const DevtoolsSpacing(),
    this.radius = const DevtoolsRadius(),
    this.sizes = const DevtoolsSizes(),
  });

  /// The default dark debugger palette.
  static const DevtoolsTheme dark = DevtoolsTheme();

  /// A light variant with the same structure.
  factory DevtoolsTheme.light() => const DevtoolsTheme(
    background: Color(0xFFF6F7F9),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFECEEF2),
    border: Color(0xFFD0D5DD),
    textPrimary: Color(0xFF14171C),
    textSecondary: Color(0xFF4A515C),
    textMuted: Color(0xFF59616D),
    accent: Color(0xFF0369A1),
    onAccent: Color(0xFFFFFFFF),
    onSolid: Color(0xFFFFFFFF),
    success: Color(0xFF1A7F37),
    warning: Color(0xFF9A6700),
    error: Color(0xFFCF222E),
    info: Color(0xFF0969DA),
    special: Color(0xFF8250DF),
    scrim: Color(0x66000000),
  );

  /// Derives a theme from a host app's [ThemeData]: surfaces, text and accent
  /// follow its color scheme; semantic colors come from the matching
  /// dark / light palette (with `error` taken from the scheme).
  factory DevtoolsTheme.fromMaterialTheme(ThemeData theme) {
    final cs = theme.colorScheme;
    final base = cs.brightness == Brightness.dark ? dark : DevtoolsTheme.light();
    return base.copyWith(
      background: theme.scaffoldBackgroundColor,
      surface: cs.surface,
      surfaceVariant: cs.surfaceContainerHighest,
      border: cs.outlineVariant,
      textPrimary: cs.onSurface,
      textSecondary: cs.onSurfaceVariant,
      textMuted: Color.alphaBlend(cs.onSurface.withValues(alpha: 0.6), cs.surface),
      accent: cs.primary,
      onAccent: cs.onPrimary,
      error: cs.error,
      uiFontFamily: theme.textTheme.bodyMedium?.fontFamily,
    );
  }

  // --- Colors -------------------------------------------------------------
  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;

  /// Text / icon color on top of [accent].
  final Color onAccent;

  /// Text color on a solid semantic fill (badges, level chips).
  final Color onSolid;
  final Color success;
  final Color warning;
  final Color error;
  final Color info;

  /// Extra hue used for "both" Xray ids and PATCH requests.
  final Color special;

  /// Dim layer behind the radial menu.
  final Color scrim;

  // --- Typography ---------------------------------------------------------
  /// Family for code-ish content (URLs, headers, bodies, JSON, SQL, logs).
  final String fontFamily;

  /// Family for labels and titles. `null` = platform default.
  final String? uiFontFamily;
  final DevtoolsTypeScale typeScale;

  // --- Metrics ------------------------------------------------------------
  final DevtoolsSpacing spacing;
  final DevtoolsRadius radius;
  final DevtoolsSizes sizes;

  // --- Derived text styles ------------------------------------------------
  TextStyle _ui(DevtoolsTextSpec s, Color color) => TextStyle(
    fontFamily: uiFontFamily,
    fontSize: s.size,
    fontWeight: s.weight,
    height: s.height,
    letterSpacing: s.letterSpacing,
    color: color,
    decoration: TextDecoration.none,
  );

  TextStyle get title => _ui(typeScale.title, textPrimary);
  TextStyle get body => _ui(typeScale.body, textPrimary);
  TextStyle get label => _ui(typeScale.label, textSecondary);

  /// Monospace style for code-ish values.
  TextStyle get code => TextStyle(
    fontFamily: fontFamily,
    fontSize: typeScale.code.size,
    fontWeight: typeScale.code.weight,
    height: typeScale.code.height,
    letterSpacing: typeScale.code.letterSpacing,
    color: textPrimary,
    decoration: TextDecoration.none,
  );

  // --- Semantic color mapping --------------------------------------------
  /// Color for an HTTP status (null = pending). 2xx success, 3xx info,
  /// 4xx warning, 5xx / failed error.
  Color statusColor(int? status, {bool failed = false}) {
    if (failed) return error;
    if (status == null) return textMuted;
    if (status >= 500) return error;
    if (status >= 400) return warning;
    if (status >= 300) return info;
    if (status >= 200) return success;
    return textMuted;
  }

  /// Color for an HTTP method.
  Color methodColor(String method) => switch (method.toUpperCase()) {
    'GET' => info,
    'POST' => success,
    'PUT' => warning,
    'PATCH' => special,
    'DELETE' => error,
    _ => textSecondary,
  };

  /// Color per log level, verbose to error.
  Color levelColor(LogLevel level) => switch (level) {
    LogLevel.verbose => textMuted,
    LogLevel.debug => info,
    LogLevel.info => success,
    LogLevel.warning => warning,
    LogLevel.error => error,
  };

  DevtoolsTheme copyWith({
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? onAccent,
    Color? onSolid,
    Color? success,
    Color? warning,
    Color? error,
    Color? info,
    Color? special,
    Color? scrim,
    String? fontFamily,
    String? uiFontFamily,
    DevtoolsTypeScale? typeScale,
    DevtoolsSpacing? spacing,
    DevtoolsRadius? radius,
    DevtoolsSizes? sizes,
  }) {
    return DevtoolsTheme(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceVariant: surfaceVariant ?? this.surfaceVariant,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      onSolid: onSolid ?? this.onSolid,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      info: info ?? this.info,
      special: special ?? this.special,
      scrim: scrim ?? this.scrim,
      fontFamily: fontFamily ?? this.fontFamily,
      uiFontFamily: uiFontFamily ?? this.uiFontFamily,
      typeScale: typeScale ?? this.typeScale,
      spacing: spacing ?? this.spacing,
      radius: radius ?? this.radius,
      sizes: sizes ?? this.sizes,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DevtoolsTheme &&
          other.background == background &&
          other.surface == surface &&
          other.surfaceVariant == surfaceVariant &&
          other.border == border &&
          other.textPrimary == textPrimary &&
          other.textSecondary == textSecondary &&
          other.textMuted == textMuted &&
          other.accent == accent &&
          other.onAccent == onAccent &&
          other.onSolid == onSolid &&
          other.success == success &&
          other.warning == warning &&
          other.error == error &&
          other.info == info &&
          other.special == special &&
          other.scrim == scrim &&
          other.fontFamily == fontFamily &&
          other.uiFontFamily == uiFontFamily &&
          other.typeScale == typeScale &&
          other.spacing == spacing &&
          other.radius == radius &&
          other.sizes == sizes;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    background,
    surface,
    surfaceVariant,
    border,
    textPrimary,
    textSecondary,
    textMuted,
    accent,
    onAccent,
    onSolid,
    success,
    warning,
    error,
    info,
    special,
    scrim,
    fontFamily,
    uiFontFamily,
    typeScale,
    spacing,
    radius,
    sizes,
  ]);

  /// Resolution order: nearest [DevtoolsThemeScope], then
  /// `Devtools.config.theme`, then the default dark theme.
  static DevtoolsTheme of(BuildContext context) => maybeOf(context) ?? resolveDefault();

  /// The scope's theme, or null when there is no [DevtoolsThemeScope] above.
  static DevtoolsTheme? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DevtoolsThemeScope>()?.theme;

  /// Config theme if set, else the default dark theme.
  static DevtoolsTheme resolveDefault() =>
      (Devtools.isInitialized ? Devtools.config.theme : null) ?? dark;

  /// A Material [ThemeData] built from the tokens, so stock widgets
  /// (switches, text fields, snack bars, tabs, buttons...) match the tools.
  ThemeData toMaterialTheme() {
    final isDark = ThemeData.estimateBrightnessForColor(background) == Brightness.dark;
    final scheme = ColorScheme(
      brightness: isDark ? Brightness.dark : Brightness.light,
      primary: accent,
      onPrimary: onAccent,
      secondary: accent,
      onSecondary: onAccent,
      error: error,
      onError: onSolid,
      surface: surface,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
      surfaceContainerHighest: surfaceVariant,
      outline: border,
      outlineVariant: border,
    );
    final roundMd = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius.md));
    OutlineInputBorder inputBorder(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius.md),
      borderSide: BorderSide(color: c),
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: uiFontFamily,
      scaffoldBackgroundColor: background,
      canvasColor: surfaceVariant,
      // Flat press feedback (a brief tint), never an expanding ripple: on tall rows
      // a ripple reads as a giant circle.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: textPrimary.withValues(alpha: 0.08),
      hoverColor: textPrimary.withValues(alpha: 0.05),
      dividerColor: border,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: textPrimary, displayColor: textPrimary),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: textSecondary, size: sizes.iconMd),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: textSecondary, iconSize: sizes.iconMd),
      ),
      appBarTheme: AppBarThemeData(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 48,
        titleTextStyle: title,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceVariant,
        contentTextStyle: body,
        actionTextColor: accent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.md),
          side: BorderSide(color: border),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? onAccent : textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent : surfaceVariant,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent : border,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: surface,
        hintStyle: body.copyWith(color: textMuted),
        contentPadding: EdgeInsets.symmetric(horizontal: spacing.md, vertical: spacing.sm + 2),
        border: inputBorder(border),
        enabledBorder: inputBorder(border),
        focusedBorder: inputBorder(accent),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: textPrimary,
        unselectedLabelColor: textSecondary,
        indicatorColor: accent,
        dividerColor: border,
        labelStyle: label.copyWith(fontWeight: FontWeight.w600, color: textPrimary),
        unselectedLabelStyle: label,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          shape: roundMd,
          textStyle: label.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: roundMd,
          textStyle: label.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: surfaceVariant,
          borderRadius: BorderRadius.circular(radius.sm),
          border: Border.all(color: border),
        ),
        textStyle: label.copyWith(color: textPrimary),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius.lg),
          side: BorderSide(color: border),
        ),
        titleTextStyle: title,
        contentTextStyle: body,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radius.lg)),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: 0.3),
        selectionHandleColor: accent,
      ),
    );
  }
}

/// Provides a [DevtoolsTheme] to the subtree (tool pages, pushed routes,
/// dialogs and sheets). Created by the overlay.
class DevtoolsThemeScope extends InheritedWidget {
  const DevtoolsThemeScope({super.key, required this.theme, required super.child});

  final DevtoolsTheme theme;

  @override
  bool updateShouldNotify(DevtoolsThemeScope oldWidget) => theme != oldWidget.theme;
}
