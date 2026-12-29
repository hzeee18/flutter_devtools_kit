import 'package:flutter/foundation.dart';
import 'dart:ui' show Locale, Offset;

import 'devtools_strings.dart';
import 'devtools_theme.dart';

/// Signature used to hand exported text (logs, cURL...) to a share sheet.
///
/// The kit has no share dependency; plug `share_plus` (or anything else) here.
typedef DevtoolsShareHandler = Future<void> Function(String text, {String? subject});

/// Network inspector settings.
@immutable
class NetworkConfig {
  const NetworkConfig({
    this.maxEntries = 500,
    this.maskSensitiveHeaders = true,
    this.sensitiveHeaders = defaultSensitiveHeaders,
    this.maskValue = '***',
    this.maxBodyBytes = 256 * 1024,
    this.captureDartIo = true,
    this.ignoreUrl,
  });

  /// Header names (case-insensitive) masked by default.
  static const Set<String> defaultSensitiveHeaders = <String>{
    'authorization',
    'proxy-authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
  };

  /// Ring buffer size.
  final int maxEntries;

  /// Replace values of [sensitiveHeaders] with [maskValue] before storing.
  final bool maskSensitiveHeaders;
  final Set<String> sensitiveHeaders;
  final String maskValue;

  /// Max request/response body bytes kept per entry (the rest is dropped).
  final int maxBodyBytes;

  /// Install a global `HttpOverrides` so plain `dart:io` traffic is captured.
  final bool captureDartIo;

  /// Return true to skip a URL (e.g. analytics or image hosts).
  final bool Function(Uri uri)? ignoreUrl;
}

/// Logs console settings.
@immutable
class LogsConfig {
  const LogsConfig({
    this.maxEntries = 2000,
    this.captureConsole = false,
    this.mutePatterns = const <String>[],
  });

  final int maxEntries;

  /// Capture console output (`debugPrint`, `print` via
  /// `Devtools.zoneSpecification`, `FlutterError.onError`,
  /// `PlatformDispatcher.onError`) into the logger.
  ///
  /// **Off by default** because console output is noisy. Explicit
  /// `Devtools.log(...)` calls are always recorded regardless. Can be toggled
  /// at runtime from the Logs screen or with `Devtools.setConsoleCapture`.
  final bool captureConsole;

  /// Entries matching any pattern are hidden in the Logs screen. Use
  /// `/regex/` for a regular expression, anything else is a substring.
  final List<String> mutePatterns;
}

/// Xray (QA identifier inspector) settings.
@immutable
class XrayConfig {
  const XrayConfig({
    this.customTargetWidgets = const <String>{},
    this.includeAllWidgets = false,
    this.namingTemplate = '{screen}_{widget}_{label}',
    this.autoRescanInterval = const Duration(milliseconds: 900),
    this.showBadgesInitially = false,
  });

  /// Extra widget class names treated as actionable.
  final Set<String> customTargetWidgets;

  /// Inspect every non-plumbing widget, not just actionable ones.
  final bool includeAllWidgets;

  /// Template for suggested ids: `{screen}`, `{widget}`, `{label}`, `{index}`.
  final String namingTemplate;

  /// While badges are visible, rescan on this interval. `null` disables it.
  final Duration? autoRescanInterval;

  final bool showBadgesInitially;
}

/// Root configuration of the toolkit.
@immutable
class DevtoolsConfig {
  const DevtoolsConfig({
    this.network = const NetworkConfig(),
    this.logs = const LogsConfig(),
    this.xray = const XrayConfig(),
    this.showBadgeCounts = true,
    this.initialButtonOffset = const Offset(0, 220),
    this.onShare,
    this.locale,
    this.strings,
    this.theme,
  });

  final NetworkConfig network;
  final LogsConfig logs;
  final XrayConfig xray;

  /// Show error / failed-request counts on the floating menu.
  final bool showBadgeCounts;

  /// Initial position of the floating button (left/top, logical pixels).
  final Offset initialButtonOffset;

  /// Optional share handler used by the "Share" actions.
  final DevtoolsShareHandler? onShare;

  /// Force a UI language (`en` / `id`). `null` follows the app / device.
  final Locale? locale;

  /// Fully custom strings; wins over [locale].
  final DevtoolsStrings? strings;

  /// Design tokens for every tool screen. `null` = the default dark debugger
  /// theme. See [DevtoolsTheme.fromMaterialTheme] to derive one from your app.
  final DevtoolsTheme? theme;
}
