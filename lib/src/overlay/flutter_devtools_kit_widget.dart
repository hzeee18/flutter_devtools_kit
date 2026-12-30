import 'package:flutter/material.dart';

import '../core/devtools.dart';
import '../core/devtools_config.dart';
import '../core/devtools_strings.dart';
import '../core/devtools_theme.dart';
import 'devtools_hud.dart';

/// Wraps your app and adds the floating devtools menu.
///
/// ```dart
/// void main() {
///   runApp(const FlutterDevtoolsKit(child: MyApp()));
/// }
/// ```
///
/// Put it **above** `MaterialApp`: the kit brings its own `Overlay`,
/// `Navigator`, `Localizations` and `Theme`, so it never depends on the app's.
///
/// In release builds the kit is off unless [allowInRelease] is true. When off
/// the widget returns [child] directly: no extra element, no hooks, no
/// overhead.
class FlutterDevtoolsKit extends StatefulWidget {
  const FlutterDevtoolsKit({
    super.key,
    required this.child,
    this.enabled,
    this.allowInRelease = false,
    this.config,
    @visibleForTesting this.debugReleaseModeOverride,
  });

  final Widget child;

  /// Master switch. When null (the default) the kit is on, and whether it
  /// survives a release build is decided by [allowInRelease] alone.
  ///
  /// Pass `false` to force it off. Do **not** pass `!kReleaseMode`: that is a
  /// second, silent release gate on top of [allowInRelease], and it is what
  /// made `allowInRelease: true` look like it had no effect in release builds.
  final bool? enabled;

  /// Lets the kit run in release builds (e.g. QA builds). Off by default.
  final bool allowInRelease;

  /// Settings. When null, whatever was passed to `Devtools.init` is used
  /// (or defaults if `init` was never called).
  final DevtoolsConfig? config;

  /// Test seam to simulate `kReleaseMode`.
  @visibleForTesting
  final bool? debugReleaseModeOverride;

  @override
  State<FlutterDevtoolsKit> createState() => _FlutterDevtoolsKitState();
}

class _FlutterDevtoolsKitState extends State<FlutterDevtoolsKit> with WidgetsBindingObserver {
  final GlobalKey _childKey = GlobalKey(debugLabel: 'devtools_child');
  final GlobalKey _hudKey = GlobalKey(debugLabel: 'devtools_hud');
  bool _wired = false;
  bool _observing = false;

  /// Resolved once per (re)configuration by `Devtools.activate`: the single
  /// place that decides on / off.
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _syncActive();
  }

  @override
  void didUpdateWidget(FlutterDevtoolsKit oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncActive();
  }

  void _syncActive() {
    // Off: this is the whole cost. No store, no observer, no hook, no timer.
    _active = Devtools.activate(
      enabled: widget.enabled ?? true,
      allowInRelease: widget.allowInRelease,
      config: widget.config,
      releaseMode: widget.debugReleaseModeOverride,
    );
    if (_active) {
      if (!_observing) {
        _observing = true;
        WidgetsBinding.instance.addObserver(this);
      }
      if (!_wired) {
        _wired = true;
        Devtools.xray.attach(
          root: () => _childKey.currentContext,
          space: () => _hudKey.currentContext?.findRenderObject(),
          viewport: () => _hudKey.currentContext?.size,
          // Status bar / notch / gesture bar: Xray never paints over them.
          safeInsets: () {
            final ctx = _hudKey.currentContext;
            return ctx == null
                ? EdgeInsets.zero
                : (MediaQuery.maybeViewPaddingOf(ctx) ?? EdgeInsets.zero);
          },
        );
      }
    } else {
      _release();
    }
  }

  void _release() {
    if (_wired) {
      _wired = false;
      Devtools.xray.detach();
    }
    if (_observing) {
      _observing = false;
      WidgetsBinding.instance.removeObserver(this);
    }
  }

  @override
  void didChangeMetrics() {
    // Rotation, resize, keyboard: Xray rectangles must be re-measured.
    if (_active && Devtools.xray.showBadges) Devtools.xray.markDirty();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted && _active) setState(() {});
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_active) return widget.child;

    final strings = DevtoolsStrings.resolve(
      custom: Devtools.config.strings,
      override: Devtools.config.locale,
      contextLocale: Localizations.maybeLocaleOf(context),
    );

    return Stack(
      textDirection: TextDirection.ltr,
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (_) {
            // Scrolling moves widgets: re-measure on the next frame (Xray only).
            if (Devtools.xray.showBadges) Devtools.xray.markDirty();
            return false;
          },
          child: KeyedSubtree(key: _childKey, child: widget.child),
        ),
        _HudShell(strings: strings, hudKey: _hudKey),
      ],
    );
  }
}

/// Supplies everything the HUD needs when there is no MaterialApp above.
class _HudShell extends StatefulWidget {
  const _HudShell({required this.strings, required this.hudKey});

  final DevtoolsStrings strings;
  final GlobalKey hudKey;

  @override
  State<_HudShell> createState() => _HudShellState();
}

class _HudShellState extends State<_HudShell> {
  late final OverlayEntry _entry = OverlayEntry(builder: (_) => DevtoolsHud(hudKey: widget.hudKey));

  DevtoolsTheme? _tokens;
  late ThemeData _materialTheme;

  ThemeData _themeFor(DevtoolsTheme tokens) {
    if (tokens != _tokens) {
      _tokens = tokens;
      _materialTheme = tokens.toMaterialTheme();
    }
    return _materialTheme;
  }

  @override
  void dispose() {
    _entry
      ..remove()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DevtoolsTheme.resolveDefault();
    Widget hud = Directionality(
      textDirection: TextDirection.ltr,
      child: DevtoolsStringsScope(
        strings: widget.strings,
        child: Localizations(
          // Material widgets need localizations; these are English defaults.
          // Our own text comes from DevtoolsStrings.
          locale: const Locale('en', 'US'),
          delegates: const <LocalizationsDelegate<dynamic>>[
            DefaultMaterialLocalizations.delegate,
            DefaultWidgetsLocalizations.delegate,
          ],
          // Scope sits above the Overlay, so every route pushed inside the
          // tool Navigator (details, sheets, dialogs) inherits it too.
          child: DevtoolsThemeScope(
            theme: tokens,
            child: Theme(
              data: _themeFor(tokens),
              child: Overlay(initialEntries: <OverlayEntry>[_entry]),
            ),
          ),
        ),
      ),
    );
    if (MediaQuery.maybeOf(context) == null) {
      hud = MediaQuery.fromView(view: View.of(context), child: hud);
    }
    return hud;
  }
}
