import 'package:flutter/foundation.dart';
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
///   runApp(FlutterDevtoolsKit(
///     enabled: !kReleaseMode,
///     child: const MyApp(),
///   ));
/// }
/// ```
///
/// Put it **above** `MaterialApp`: the kit brings its own `Overlay`,
/// `Navigator`, `Localizations` and `Theme`, so it never depends on the app's.
///
/// When disabled (or in release without [allowInRelease]) the widget returns
/// [child] directly: no extra element, no hooks, no overhead.
class FlutterDevtoolsKit extends StatefulWidget {
  const FlutterDevtoolsKit({
    super.key,
    required this.child,
    this.enabled = !kReleaseMode,
    this.allowInRelease = false,
    this.config,
    @visibleForTesting this.debugReleaseModeOverride,
  });

  final Widget child;

  /// Master switch. Defaults to `!kReleaseMode`.
  final bool enabled;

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

  bool get _active {
    final release = widget.debugReleaseModeOverride ?? kReleaseMode;
    return widget.enabled && (!release || widget.allowInRelease);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncActive();
  }

  @override
  void didUpdateWidget(FlutterDevtoolsKit oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncActive();
  }

  void _syncActive() {
    if (_active) {
      final cfg = widget.config;
      if (cfg != null || !Devtools.isInitialized) Devtools.init(cfg ?? const DevtoolsConfig());
      if (!_wired) {
        _wired = true;
        Devtools.xray.attach(
          root: () => _childKey.currentContext,
          space: () => _hudKey.currentContext?.findRenderObject(),
          viewport: () => _hudKey.currentContext?.size,
        );
      }
    } else if (_wired) {
      _wired = false;
      Devtools.xray.detach();
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted && _active) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_wired) Devtools.xray.detach();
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
        KeyedSubtree(key: _childKey, child: widget.child),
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
    if (!identical(tokens, _tokens)) {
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
