import 'dart:async';
import 'dart:ui' show ErrorCallback, Offset, PlatformDispatcher;

import 'package:flutter/foundation.dart';

import '../logs/devtools_event_formatter.dart';
import '../logs/devtools_logger.dart';
import '../logs/log_entry.dart';
import '../network/io_overrides.dart';
import '../network/network_dedupe.dart';
import '../network/network_store.dart';
import '../network/sim/network_sim_store.dart';
import '../router/router_store.dart';
import '../xray/xray_controller.dart';
import 'devtools_config.dart';

/// Global entry point of the toolkit.
///
/// Everything is usable without [init]; calling [init] early in `main()`
/// additionally installs the network capture (`dart:io` overrides) so nothing
/// before `runApp` is missed.
class Devtools {
  const Devtools._();

  static DevtoolsConfig _config = const DevtoolsConfig();
  static final NetworkStore _network = NetworkStore();
  static final DevtoolsLogger _logger = DevtoolsLogger()
    ..networkProvider = (() => _network.entries);
  static final XrayController _xray = XrayController();
  static final RouterStore _router = RouterStore();
  static final ValueNotifier<bool> _consoleCapture = ValueNotifier<bool>(false);
  static final ValueNotifier<bool> _valueTypes = ValueNotifier<bool>(true);

  /// The one on / off decision. Defaults to "on except in release"; resolved
  /// by [init] / [activate] (see [resolveEnabled]). Every capture path checks
  /// it first, so a disabled kit records and allocates nothing.
  static bool _enabled = !kReleaseMode;
  static bool _initialized = false;
  static bool _consoleHooksInstalled = false;
  static DebugPrintCallback? _previousDebugPrint;
  static DebugPrintCallback? _ourDebugPrint;
  static FlutterExceptionHandler? _previousFlutterOnError;
  static FlutterExceptionHandler? _ourFlutterOnError;
  static ErrorCallback? _previousPlatformOnError;
  static ErrorCallback? _ourPlatformOnError;

  /// Remembered position of the floating button for this app session.
  static Offset? buttonOffset;

  /// Remembered position of the Xray "selected" chip and of the locate bar.
  static Offset? pickChipOffset;
  static Offset? locateBarOffset;

  static DevtoolsConfig get config => _config;

  /// Whether the kit is on. `false` in release builds (unless
  /// `allowInRelease`), when `enabled: false` was passed, and before anything
  /// turned it on in release. When `false` every API is a cheap no-op.
  static bool get enabled => _enabled;

  /// Whether [init] has applied a config (never true while [enabled] is false).
  static bool get isInitialized => _initialized;
  static NetworkStore get network => _network;

  /// Network Simulation (fault injection) state. Created on first access;
  /// never touched while the kit is off.
  static NetworkSimStore get networkSim => _network.sim;
  static DevtoolsLogger get logger => _logger;
  static XrayController get xray => _xray;
  static RouterStore get router => _router;

  /// Whether console capture is currently on (listenable for UI).
  static ValueListenable<bool> get consoleCapture => _consoleCapture;

  /// Whether `// Type` hints are shown next to values (listenable for UI).
  static ValueNotifier<bool> get valueTypes => _valueTypes;

  /// Whether the toolkit should run, given the user's flags.
  ///
  /// Hidden in release builds unless [allowInRelease] is true. Pure: it does
  /// not change [enabled] (see [resolveEnabled]).
  static bool isActive({required bool enabled, bool allowInRelease = false, bool? releaseMode}) {
    if (!enabled) return false;
    return !(releaseMode ?? _isRelease) || allowInRelease;
  }

  /// Test seam for `kReleaseMode`.
  @visibleForTesting
  static bool? debugReleaseModeOverride;

  static bool get _isRelease => debugReleaseModeOverride ?? kReleaseMode;

  /// Decides, in one place, whether the kit is on and stores the result in
  /// [enabled]. Turning it off also removes every hook that was installed.
  static bool resolveEnabled({
    bool enabled = true,
    bool allowInRelease = false,
    bool? releaseMode,
  }) {
    final on = isActive(enabled: enabled, allowInRelease: allowInRelease, releaseMode: releaseMode);
    if (!on && _initialized) _teardown();
    return _enabled = on;
  }

  /// Applies [config]; installs network capture and, if
  /// `config.logs.captureConsole` is true, console capture.
  ///
  /// **In a release build this is a no-op** (the config is only remembered)
  /// unless `config.allowInRelease` is true: no store is created, no
  /// `HttpOverrides` installed, no file touched.
  static void init([DevtoolsConfig config = const DevtoolsConfig()]) {
    _config = config;
    if (!resolveEnabled(allowInRelease: config.allowInRelease)) return;
    _apply(config);
  }

  /// What `FlutterDevtoolsKit` calls: decides [enabled] from the wrapper flags
  /// and, when on, applies [config] (or the one given to [init], or defaults).
  /// Returns whether the kit is on. When off nothing else happens.
  static bool activate({
    required bool enabled,
    required bool allowInRelease,
    DevtoolsConfig? config,
    bool? releaseMode,
  }) {
    if (config != null) _config = config;
    final on = resolveEnabled(
      enabled: enabled,
      allowInRelease: allowInRelease || _config.allowInRelease,
      releaseMode: releaseMode,
    );
    if (!on) return false;
    if (config != null || !_initialized) _apply(_config);
    return true;
  }

  static void _apply(DevtoolsConfig config) {
    final firstTime = !_initialized;
    _initialized = true;
    _config = config;
    _network.configure(config.network);
    _logger.configure(config.logs);
    _xray.configure(config.xray);
    _router.configure(config.router);

    if (config.network.captureDartIo && !kIsWeb) {
      DevtoolsHttpOverrides.install(_network);
    }
    // The config only decides the initial console state; later runtime
    // toggles are not overridden by a repeated init().
    if (firstTime) {
      // Only touch (and so allocate) the simulation store when the code asks
      // for something to be on.
      if (!config.networkSim.isDefault) {
        _network.sim.configure(enabled: config.networkSim.enabled, rules: config.networkSim.rules);
      }
      setConsoleCapture(config.logs.captureConsole);
      _valueTypes.value = config.showValueTypes;
    }
  }

  /// Removes every hook (used when the kit gets switched off at runtime).
  static void _teardown() {
    _removeConsoleHooks();
    _consoleCapture.value = false;
    DevtoolsHttpOverrides.uninstall();
    NetworkDedupe.overridesActive = false;
    _network.resetSimulation();
    _logger.configure(const LogsConfig()); // stops the file writer
    _initialized = false;
  }

  /// Turns console capture on or off at runtime.
  ///
  /// On: wraps `debugPrint`, `FlutterError.onError` and
  /// `PlatformDispatcher.onError`. Off: restores the originals, so nothing is
  /// buffered and there is no overhead.
  static void setConsoleCapture(bool enabled) {
    if (!_enabled) return;
    if (enabled == _consoleHooksInstalled) {
      _consoleCapture.value = enabled;
      return;
    }
    if (enabled) {
      _installConsoleHooks();
    } else {
      _removeConsoleHooks();
    }
    _consoleCapture.value = enabled;
  }

  static void _installConsoleHooks() {
    _consoleHooksInstalled = true;

    _previousDebugPrint = debugPrint;
    _ourDebugPrint = (String? message, {int? wrapWidth}) {
      if (_consoleHooksInstalled && message != null) {
        _logger.add(message, level: LogLevel.debug, tag: 'print', source: LogSource.console);
      }
      _previousDebugPrint?.call(message, wrapWidth: wrapWidth);
    };
    debugPrint = _ourDebugPrint!;

    _previousFlutterOnError = FlutterError.onError;
    _ourFlutterOnError = (details) {
      if (_consoleHooksInstalled) {
        _logger.add(
          details.exceptionAsString(),
          level: LogLevel.error,
          tag: 'flutter',
          error: details.exception,
          stackTrace: details.stack,
          source: LogSource.flutterError,
        );
      }
      (_previousFlutterOnError ?? FlutterError.presentError).call(details);
    };
    FlutterError.onError = _ourFlutterOnError;

    _previousPlatformOnError = PlatformDispatcher.instance.onError;
    _ourPlatformOnError = (error, stack) {
      if (_consoleHooksInstalled) {
        _logger.add(
          error.toString(),
          level: LogLevel.error,
          tag: 'platform',
          error: error,
          stackTrace: stack,
          source: LogSource.flutterError,
        );
      }
      return _previousPlatformOnError?.call(error, stack) ?? false;
    };
    PlatformDispatcher.instance.onError = _ourPlatformOnError;
  }

  static void _removeConsoleHooks() {
    // The flag gates every wrapper, so even a hook someone chained on top of
    // ours stops recording. We only restore a slot if it is still ours.
    _consoleHooksInstalled = false;
    if (identical(debugPrint, _ourDebugPrint) && _previousDebugPrint != null) {
      debugPrint = _previousDebugPrint!;
    }
    if (identical(FlutterError.onError, _ourFlutterOnError)) {
      FlutterError.onError = _previousFlutterOnError;
    }
    if (identical(PlatformDispatcher.instance.onError, _ourPlatformOnError)) {
      PlatformDispatcher.instance.onError = _previousPlatformOnError;
    }
    _previousDebugPrint = _ourDebugPrint = null;
    _previousFlutterOnError = _ourFlutterOnError = null;
    _previousPlatformOnError = _ourPlatformOnError = null;
  }

  /// Zone spec that records `print(...)` while console capture is on.
  ///
  /// ```dart
  /// runZonedGuarded(() => runApp(...), (e, s) {}, zoneSpecification: Devtools.zoneSpecification);
  /// ```
  static ZoneSpecification get zoneSpecification => ZoneSpecification(
    print: (self, parent, zone, line) {
      if (_enabled && _consoleCapture.value) {
        _logger.add(line, level: LogLevel.debug, tag: 'print', source: LogSource.console);
      }
      parent.print(zone, line);
    },
  );

  /// Logs a message into the devtools console. Always recorded, independent of
  /// console capture.
  static void log(
    String message, {
    LogLevel level = LogLevel.info,
    String? tag,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!_enabled) return;
    _logger.add(message, level: level, tag: tag, error: error, stackTrace: stackTrace);
  }

  /// Shareable plain-text report: device / app info, the latest [maxLogs] log
  /// entries and the latest [maxNetwork] requests.
  static String buildReport({int maxLogs = 200, int maxNetwork = 20}) =>
      _enabled ? _logger.buildReport(maxLogs: maxLogs, maxNetwork: maxNetwork) : '';

  // --- State management helpers (no dependency on bloc / riverpod) ---------
  // Each logs with the tag `bloc` / `riverpod`, so the Logs tag filter works.

  /// Bloc `onEvent`. Level: debug.
  static void logBlocEvent(Object? bloc, Object? event) {
    if (!_enabled) return;
    _logger.add(
      DevtoolsEventFormatter.blocEvent(bloc, event),
      level: LogLevel.debug,
      tag: DevtoolsEventFormatter.blocTag,
    );
  }

  /// Bloc `onTransition`. Level: info.
  static void logBlocTransition(
    Object? bloc, {
    required Object? event,
    required Object? currentState,
    required Object? nextState,
  }) {
    if (!_enabled) return;
    _logger.add(
      DevtoolsEventFormatter.blocTransition(
        bloc,
        event: event,
        currentState: currentState,
        nextState: nextState,
      ),
      tag: DevtoolsEventFormatter.blocTag,
    );
  }

  /// Bloc / Cubit `onChange`. Level: info.
  static void logBlocChange(Object? bloc, {Object? currentState, Object? nextState}) {
    if (!_enabled) return;
    _logger.add(
      DevtoolsEventFormatter.blocChange(bloc, currentState: currentState, nextState: nextState),
      tag: DevtoolsEventFormatter.blocTag,
    );
  }

  /// Bloc / Cubit `onError`. Level: error.
  static void logBlocError(Object? bloc, Object error, [StackTrace? stackTrace]) {
    if (!_enabled) return;
    _logger.add(
      DevtoolsEventFormatter.blocError(bloc, error),
      level: LogLevel.error,
      tag: DevtoolsEventFormatter.blocTag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// Riverpod `didAddProvider`. [provider] is the provider object (or a name).
  /// Level: debug.
  static void logRiverpodAdd(Object provider, Object? value) {
    if (!_enabled) return;
    _logger.add(
      DevtoolsEventFormatter.riverpodAdd(DevtoolsEventFormatter.providerName(provider), value),
      level: LogLevel.debug,
      tag: DevtoolsEventFormatter.riverpodTag,
    );
  }

  /// Riverpod `didUpdateProvider`. Level: info.
  static void logRiverpodUpdate(Object provider, Object? previous, Object? next) {
    if (!_enabled) return;
    _logger.add(
      DevtoolsEventFormatter.riverpodUpdate(
        DevtoolsEventFormatter.providerName(provider),
        previous,
        next,
      ),
      tag: DevtoolsEventFormatter.riverpodTag,
    );
  }

  /// Riverpod `didDisposeProvider`. Level: verbose.
  static void logRiverpodDispose(Object provider) {
    if (!_enabled) return;
    _logger.add(
      DevtoolsEventFormatter.riverpodDispose(DevtoolsEventFormatter.providerName(provider)),
      level: LogLevel.verbose,
      tag: DevtoolsEventFormatter.riverpodTag,
    );
  }

  /// Riverpod `providerDidFail`. Level: error.
  static void logRiverpodFail(Object provider, Object error, [StackTrace? stackTrace]) {
    if (!_enabled) return;
    _logger.add(
      DevtoolsEventFormatter.riverpodFail(DevtoolsEventFormatter.providerName(provider), error),
      level: LogLevel.error,
      tag: DevtoolsEventFormatter.riverpodTag,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// Restores every hook and clears all state. Intended for tests.
  @visibleForTesting
  static void reset() {
    _removeConsoleHooks();
    _consoleCapture.value = false;
    _valueTypes.value = true;
    DevtoolsHttpOverrides.uninstall();
    NetworkDedupe.overridesActive = false;
    _network.resetSimulation();
    _initialized = false;
    _enabled = !kReleaseMode;
    _config = const DevtoolsConfig();
    _network
      ..configure(const NetworkConfig())
      ..clear();
    _logger
      ..configure(const LogsConfig())
      ..clear();
    _xray.reset();
    _router
      ..configure(const RouterInspectorConfig())
      ..reset();
    debugReleaseModeOverride = null;
    buttonOffset = null;
    pickChipOffset = null;
    locateBarOffset = null;
  }
}
