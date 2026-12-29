import 'dart:async';
import 'dart:ui' show ErrorCallback, Offset, PlatformDispatcher;

import 'package:flutter/foundation.dart';

import '../logs/devtools_logger.dart';
import '../logs/log_entry.dart';
import '../network/io_overrides.dart';
import '../network/network_dedupe.dart';
import '../network/network_store.dart';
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
  static final DevtoolsLogger _logger = DevtoolsLogger();
  static final XrayController _xray = XrayController();
  static final ValueNotifier<bool> _consoleCapture = ValueNotifier<bool>(false);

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

  static DevtoolsConfig get config => _config;

  /// Whether [init] has run.
  static bool get isInitialized => _initialized;
  static NetworkStore get network => _network;
  static DevtoolsLogger get logger => _logger;
  static XrayController get xray => _xray;

  /// Whether console capture is currently on (listenable for UI).
  static ValueListenable<bool> get consoleCapture => _consoleCapture;

  /// Whether the toolkit should run, given the user's flags.
  ///
  /// Hidden in release builds unless [allowInRelease] is true.
  static bool isActive({required bool enabled, bool allowInRelease = false}) {
    if (!enabled) return false;
    return !_isRelease || allowInRelease;
  }

  /// Test seam for `kReleaseMode`.
  @visibleForTesting
  static bool? debugReleaseModeOverride;

  static bool get _isRelease => debugReleaseModeOverride ?? kReleaseMode;

  /// Applies [config]; installs network capture and, if
  /// `config.logs.captureConsole` is true, console capture.
  static void init([DevtoolsConfig config = const DevtoolsConfig()]) {
    final firstTime = !_initialized;
    _initialized = true;
    _config = config;
    _network.configure(config.network);
    _logger.configure(config.logs);
    _xray.configure(config.xray);

    if (config.network.captureDartIo && !kIsWeb) {
      DevtoolsHttpOverrides.install(_network);
    }
    // The config only decides the initial console state; later runtime
    // toggles are not overridden by a repeated init().
    if (firstTime) setConsoleCapture(config.logs.captureConsole);
  }

  /// Turns console capture on or off at runtime.
  ///
  /// On: wraps `debugPrint`, `FlutterError.onError` and
  /// `PlatformDispatcher.onError`. Off: restores the originals, so nothing is
  /// buffered and there is no overhead.
  static void setConsoleCapture(bool enabled) {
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
      if (_consoleCapture.value) {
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
    _logger.add(message, level: level, tag: tag, error: error, stackTrace: stackTrace);
  }

  /// Restores every hook and clears all state. Intended for tests.
  @visibleForTesting
  static void reset() {
    _removeConsoleHooks();
    _consoleCapture.value = false;
    DevtoolsHttpOverrides.uninstall();
    NetworkDedupe.overridesActive = false;
    _initialized = false;
    _config = const DevtoolsConfig();
    _network
      ..configure(const NetworkConfig())
      ..clear();
    _logger
      ..configure(const LogsConfig())
      ..clear();
    _xray.reset();
    debugReleaseModeOverride = null;
    buttonOffset = null;
  }
}
