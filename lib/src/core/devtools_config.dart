import 'dart:io' show Directory;
import 'dart:ui' show Locale, Offset;

import 'package:flutter/foundation.dart';

import '../logs/log_entry.dart';
import '../network/body_mask.dart';
import '../network/sim/sim_rules.dart';
import '../router/route_details.dart';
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
    this.maskSensitiveBody = true,
    this.sensitiveBodyKeys = BodyMask.defaultKeys,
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

  /// Replace credential values inside JSON and form-encoded bodies with
  /// [maskValue] before storing. On by default: a token endpoint carries its
  /// secret in the body, and the inspector offers copy and cURL export.
  final bool maskSensitiveBody;

  /// Body keys treated as credentials, compared ignoring case, `-` and `_`.
  final Set<String> sensitiveBodyKeys;

  /// The masker these settings describe.
  BodyMask get bodyMask =>
      BodyMask(enabled: maskSensitiveBody, keys: sensitiveBodyKeys, maskValue: maskValue);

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

/// Network Simulation (fault injection) defaults. Everything is **off** unless
/// you say otherwise; the values only seed the runtime state on first init,
/// later changes made on the Simulation page are never overridden.
@immutable
class NetworkSimConfig {
  const NetworkSimConfig({this.enabled = false, this.rules = const SimRules()});

  /// The master switch at startup.
  final bool enabled;

  /// Initial rules (global scope: they apply to every request).
  final SimRules rules;

  /// Whether this config differs from "all off".
  bool get isDefault => !enabled && !rules.anyActive;
}

/// Logs console settings.
@immutable
class LogsConfig {
  const LogsConfig({
    this.maxEntries = 2000,
    this.captureConsole = false,
    this.mutePatterns = const <String>[],
    this.enableFileLog = false,
    this.logDirectory,
    this.maxFileSizeBytes = 2 * 1024 * 1024,
    this.maxFiles = 3,
    this.fileLogLevel = LogLevel.verbose,
    this.prettyConsole = false,
    this.ansiColors,
    this.extraReportInfo = const <String, String>{},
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

  /// Persist log entries to rotating files so they survive a crash or kill.
  ///
  /// **Off by default.** Writes are batched and asynchronous, never throw into
  /// the app (a failure turns file logging off and leaves one warning in the
  /// console), and are flushed when the app is paused / detached and whenever
  /// an error entry is recorded.
  final bool enableFileLog;

  /// Where files go. `null` = `<application support>/devtools_logs`
  /// (via `path_provider`).
  final Directory? logDirectory;

  /// Rotate when the active file would exceed this many bytes.
  final int maxFileSizeBytes;

  /// Files kept, active one included (`devtools.log`, `devtools.1.log`, ...).
  final int maxFiles;

  /// Minimum level written to files (the in-memory console keeps everything).
  final LogLevel fileLogLevel;

  /// Also print every `Devtools.log` entry to the console, formatted: aligned
  /// level, timestamp, tag, indented multi-line message / error / stack, and
  /// ANSI colors when supported. Independent of [captureConsole]. Console
  /// output captured from `print` / Flutter errors is not re-printed.
  final bool prettyConsole;

  /// ANSI colors for [prettyConsole]. `null` = auto-detect (colors only when
  /// stdout is a terminal that supports them, which is rarely the case on a
  /// phone); `true` forces colors (IDE run consoles render them); `false`
  /// plain text.
  final bool? ansiColors;

  /// Extra lines for the crash report header, e.g.
  /// `{'App version': '1.4.2 (87)', 'User': 'qa-12'}`. No `package_info_plus`
  /// dependency is needed: pass what you know.
  final Map<String, String> extraReportInfo;

  /// Whether file-logging behaviour is identical (so a running writer can be
  /// kept instead of being recreated).
  bool sameFileSettings(LogsConfig o) =>
      enableFileLog == o.enableFileLog &&
      logDirectory?.path == o.logDirectory?.path &&
      maxFileSizeBytes == o.maxFileSizeBytes &&
      maxFiles == o.maxFiles &&
      fileLogLevel == o.fileLogLevel;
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
    this.locateScrollDuration = const Duration(milliseconds: 300),
  });

  /// Duration of the scroll that brings a located widget into view.
  final Duration locateScrollDuration;

  /// Extra widget class names treated as actionable.
  final Set<String> customTargetWidgets;

  /// Inspect every non-plumbing widget, not just actionable ones.
  final bool includeAllWidgets;

  /// Template for suggested ids: `{screen}`, `{file}`, `{widget}`, `{label}`,
  /// `{index}` (see `XrayNaming.placeholders`). The same placeholders work in the
  /// CLI (`--template`). Can also be changed at runtime from the Xray page.
  final String namingTemplate;

  /// While badges are visible, rescan on this interval. `null` disables it.
  final Duration? autoRescanInterval;

  final bool showBadgesInitially;

  /// Copy with some fields replaced.
  XrayConfig copyWith({
    Set<String>? customTargetWidgets,
    bool? includeAllWidgets,
    String? namingTemplate,
    Duration? autoRescanInterval,
    bool? showBadgesInitially,
    Duration? locateScrollDuration,
  }) => XrayConfig(
    locateScrollDuration: locateScrollDuration ?? this.locateScrollDuration,
    customTargetWidgets: customTargetWidgets ?? this.customTargetWidgets,
    includeAllWidgets: includeAllWidgets ?? this.includeAllWidgets,
    namingTemplate: namingTemplate ?? this.namingTemplate,
    autoRescanInterval: autoRescanInterval ?? this.autoRescanInterval,
    showBadgesInitially: showBadgesInitially ?? this.showBadgesInitially,
  );
}

/// Router inspector settings.
///
/// Named `RouterInspectorConfig` to not clash with Flutter's `RouterConfig`.
@immutable
class RouterInspectorConfig {
  const RouterInspectorConfig({this.maxHistory = 200, this.stateExtractor});

  /// Ring buffer size of the route event history.
  final int maxHistory;

  /// Optional hook that adds go_router / auto_route data (full URI, params,
  /// `extra`, typed args). Called when a route is pushed or replaced. See
  /// `RouteDetails.fromState` for a one-liner.
  final RouteStateExtractor? stateExtractor;
}

/// Root configuration of the toolkit.
@immutable
class DevtoolsConfig {
  const DevtoolsConfig({
    this.network = const NetworkConfig(),
    this.networkSim = const NetworkSimConfig(),
    this.logs = const LogsConfig(),
    this.xray = const XrayConfig(),
    this.router = const RouterInspectorConfig(),
    this.allowInRelease = false,
    this.showBadgeCounts = true,
    this.showValueTypes = true,
    this.initialButtonOffset = const Offset(0, 220),
    this.onShare,
    this.locale,
    this.strings,
    this.theme,
  });

  final NetworkConfig network;

  /// Defaults of the Network Simulation tool (all off by default).
  final NetworkSimConfig networkSim;
  final LogsConfig logs;
  final XrayConfig xray;
  final RouterInspectorConfig router;

  /// Lets the kit run in release builds (e.g. QA builds). Off by default: in
  /// release `Devtools.init` and every API are no-ops. `FlutterDevtoolsKit`'s
  /// own `allowInRelease` has the same effect; either one is enough.
  final bool allowInRelease;

  /// Show the red dot on the floating menu when there are failed requests or
  /// error logs.
  final bool showBadgeCounts;

  /// Show the type of each value as an italic `// Type` hint next to it
  /// (route arguments and params, JSON bodies, headers, log errors). Copied
  /// text never contains the hints. The initial state: it can be toggled at
  /// runtime from the tool pages.
  final bool showValueTypes;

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
