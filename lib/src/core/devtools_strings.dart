import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/widgets.dart';

import '../logs/log_entry.dart';
import '../network/sim/sim_plan.dart' show SimOutcome;
import '../network/sim/sim_rules.dart' show SimErrorKind;
import '../router/route_entry.dart';

/// All user-visible text of the toolkit. English and Indonesian are built in.
///
/// Extend [DevtoolsStringsEn] and override what you need to customise:
///
/// ```dart
/// class MyStrings extends DevtoolsStringsEn {
///   const MyStrings();
///   @override
///   String get tabLogs => 'Console';
/// }
/// ```
abstract class DevtoolsStrings {
  const DevtoolsStrings();

  /// Resolution order: [custom] > [override] > [contextLocale] >
  /// [platformLocale] (defaults to the device locale) > English.
  static DevtoolsStrings resolve({
    DevtoolsStrings? custom,
    Locale? override,
    Locale? contextLocale,
    Locale? platformLocale,
  }) {
    if (custom != null) return custom;
    final locale = override ?? contextLocale ?? platformLocale ?? _platformLocale();
    return forLocale(locale);
  }

  static Locale? _platformLocale() {
    try {
      return PlatformDispatcher.instance.locale;
    } catch (_) {
      return null;
    }
  }

  /// Built-in strings for [locale]; unknown languages fall back to English.
  static DevtoolsStrings forLocale(Locale? locale) {
    switch (locale?.languageCode) {
      case 'id':
      case 'in': // legacy Android code for Indonesian
        return const DevtoolsStringsId();
      default:
        return const DevtoolsStringsEn();
    }
  }

  /// Strings provided by the nearest toolkit scope.
  static DevtoolsStrings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<DevtoolsStringsScope>();
    return scope?.strings ?? resolve(contextLocale: Localizations.maybeLocaleOf(context));
  }

  // Tabs / tools
  String get tabNetwork;
  String get tabLogs;
  String get tabDb;
  String get tabXray;
  String get tabRouter;
  String get menuOpen;
  String get menuClose;

  // Common
  String get close;
  String get clear;
  String get copy;
  String get copied;
  String get share;
  String get search;
  String get all;
  String get none;

  // Network
  String get networkEmpty;
  String get networkSearchHint;
  String get filterErrors;
  String get overview;
  String get request;
  String get response;
  String get url;
  String get method;
  String get status;
  String get duration;
  String get size;
  String get started;
  String get finished;
  String get source;
  String get headers;
  String get body;
  String get noBody;
  String get noHeaders;
  String get copyCurl;
  String get curlCopied;
  String get copyUrl;
  String get urlCopied;
  String get pending;
  String get failed;
  String get bodyTruncated;
  String get headersMaskedNote;
  String get error;
  String get copyBody;
  String get bodyCopied;
  String requestCount(int count);

  // Logs
  String get logsEmpty;
  String get logsSearchHint;
  String get allTags;
  String get logsCaptureConsole;
  String get logsCaptureConsoleHint;
  String get logsBuildInfo;
  String get logsFilters;
  String get logsMuteHint;
  String get sourceApp;
  String get sourceConsole;
  String get sourceFlutterErrors;
  String get stackTrace;
  String get copyAll;
  String get logsCopied;
  String get shareAll;
  String levelName(LogLevel level);
  String logCount(int count);

  // Logs: report and files
  String get logsMore;
  String get reportShare;
  String get reportCopy;
  String get reportSave;
  String get reportCopied;
  String reportSaved(String path);
  String get reportSaveFailed;
  String get logFiles;
  String get logFilesEmpty;
  String get logFilesDisabled;
  String get logFileCopied;
  String get logFileShare;
  String get logFilesDelete;
  String get logFileReadFailed;

  // DB
  String get dbTitle;
  String get dbIntro;
  String get dbOpenInspector;
  String get dbOpenBrowser;
  String get dbHintRegister;

  // Xray
  String get xrayShowBadges;
  String get xrayShowBadgesHint;
  String get xrayRescan;
  String get xrayTotal;
  String get xrayHasId;
  String get xrayMissingId;
  String get xraySearchHint;
  String get xrayEmpty;
  String get xrayCopyId;
  String get xrayWidget;
  String get xrayScreen;
  String get xrayLabel;
  String get xrayIdType;
  String get xraySuggested;
  String get xrayBounds;
  String get xrayNoId;
  String xrayCopiedToast(String id);
  String get xrayQuickOn;
  String get xrayQuickOff;
  String get xrayItemHint;
  String get xrayScopeNote;
  String xrayOffScreenCount(int count);
  String get xrayOffScreen;
  String get xrayShowAllWidgets;
  String get xrayShowAllWidgetsHint;
  String xraySelectedCount(int count);
  String get xrayClearSelection;
  String get xraySelectForGeneration;
  String get xrayUnselect;
  String get xraySelectRow;
  String get xrayExportSelection;
  String get xraySelectionCopy;
  String get xraySelectionCopied;
  String get xraySelectionShare;
  String get xraySelectionSave;
  String xraySelectionSaved(String path);
  String get xraySelectionSaveFailed;
  String get xraySelectionNothing;
  String get xraySource;
  String get xraySourceUnknown;
  String get xrayLocate;
  String get xrayLocateBack;
  String get xrayA11yHint;
  String get xrayLocateOnlyHint;
  String xraySelectionNoSource(int count);
  String get xrayLocateScrolledOut;
  String get xrayLocateScrollTo;
  String get xrayLocateSelect;
  String get xrayLocateSelected;
  String get xrayLocateScrolled;
  String get xrayLocateOffScreen;
  String get xrayLocateGone;
  String get xrayLocateCovered;
  String get xrayLayerPage;
  String get xrayLayerDialog;
  String get xrayLayerSheet;
  String get xrayLayerMenu;
  String get xrayLayerDrawer;
  String get xrayLayerSnackbar;
  String get xrayLayerBanner;
  String get xrayLayerTooltip;
  String get xrayLayerCovered;
  String get xrayRename;
  String get xrayRenameTitle;
  String get xrayRenameField;
  String get xrayRenameSave;
  String get xrayRenameCancel;
  String get xrayRenameReset;
  String get xrayCustomBadge;
  String get xrayIdValid;
  String get xrayIdEmpty;
  String get xrayIdSpaces;
  String get xrayIdUppercase;
  String get xrayIdLeadingDigit;
  String get xrayIdInvalidChars;
  String get xrayIdUnderscores;
  String get xrayIdTooLong;
  String get xrayIdClash;
  String get xrayNaming;
  String get xrayNamingTitle;
  String get xrayNamingField;
  String get xrayNamingPlaceholders;
  String get xrayNamingPreview;
  String get xrayNamingPreviewNone;
  String get xrayNamingReset;
  String get xrayNamingApply;
  String get xrayNamingKeeps;
  String get xrayNamingUnknown;

  // Values
  String get valueTypesShow;
  String get valueTypesHide;
  String valueOpaqueHint(String type);

  // Router
  String get routerNotInstalled;
  String get routerEmpty;
  String get routerStack;
  String get routerHistory;
  String get routerSearchHint;
  String get routerCurrent;
  String get routerHistoryEmpty;
  String get routerPathParams;
  String get routerQueryParams;
  String get routerArguments;
  String get routerExtra;
  String get routerNoValues;
  String get routerRoute;
  String get routerLocation;
  String get routerEvent;
  String get routerDepthLabel;
  String get routerTime;
  String get routerPrevious;
  String get routerNavigator;
  String get routerRouteType;
  String get routerCopyName;
  String get routerNameCopied;
  String get routerCopyEntry;
  String get routerEntryCopied;
  String get routerClearHistory;
  String routerEventName(RouteEventType type);
  String routerDepth(int depth);
  String routerRouteCount(int count);
  String routerEventCount(int count);

  // Network Simulation
  String get tabSimulation;
  String get simMaster;
  String get simMasterHint;
  String get simActiveBanner;
  String get simReset;
  String get simSummaryTitle;
  String get simSummaryOff;
  String get simSummaryNone;
  String get simSummaryOffline;
  String simSummaryDelay(int ms, int jitterMs);
  String simSummaryError(SimErrorKind kind, int statusCode);
  String simSummaryMock(int statusCode);
  String get simEffectTitle;
  String get simFail;
  String get simFailHint;
  String get simRespond;
  String get simRespondHint;
  String get simPassThrough;
  String get simPassThroughHint;
  String get simDelayIgnored;
  String get simIdleBanner;
  String simMatched(String pattern);
  String simSummaryRules(int count);
  String get simSimulateThis;
  String get simRuleAdded;
  String get simRuleAddedOff;
  String get simRulesTitle;
  String get simRulesEmpty;
  String get simAddRule;
  String get simGlobalTitle;
  String get simGlobalHint;
  String get simRuleDelete;
  String get simRuleMoveUp;
  String get simRuleMoveDown;
  String get simRuleTitle;
  String get simRulePattern;
  String get simRulePatternHint;
  String get simRuleMethod;
  String get simMethodAny;
  String get simRuleSave;
  String get simRuleCancel;
  String get simOffline;
  String get simOfflineHint;
  String get simLoss;
  String get simLossHint;
  String get simLossPercent;
  String simLossTally(int dropped, int considered);
  String get simDelay;
  String get simDelayHint;
  String get simPresetSlow3g;
  String get simPreset2g;
  String get simPresetEdge;
  String get simPreset3g;
  String get simPreset4g;
  String get simPresetWifi;
  String get simPreset500;
  String get simPreset2s;
  String get simDelayMs;
  String get simJitterMs;
  String get simError;
  String get simErrorHint;
  String simErrorKindLabel(SimErrorKind kind);
  String get simErrorStatusCode;
  String get simErrorBody;
  String get simMock;
  String get simMockHint;
  String get simMockStatus;
  String get simMockHeaders;
  String get simMockHeadersHint;
  String get simMockBody;
  String get simJsonValid;
  String simJsonInvalid(String message);
  String simHeaderInvalid(String line);
  String get simStatusInvalid;
  String get simNotApplied;
  String get simExclusiveNote;
  String get simBadge;
  String simDelayed(int ms);
  String simOutcomeLabel(SimOutcome outcome, int? statusCode);
  String get simRuleApplied;
  String get simNoteSimulated;
}

/// Delivers the resolved [DevtoolsStrings] down the tree.
class DevtoolsStringsScope extends InheritedWidget {
  const DevtoolsStringsScope({super.key, required this.strings, required super.child});

  final DevtoolsStrings strings;

  @override
  bool updateShouldNotify(DevtoolsStringsScope oldWidget) => strings != oldWidget.strings;
}

/// English.
class DevtoolsStringsEn extends DevtoolsStrings {
  const DevtoolsStringsEn();

  @override
  String get tabNetwork => 'Network';
  @override
  String get tabLogs => 'Logs';
  @override
  String get tabDb => 'DB';
  @override
  String get tabXray => 'Xray';
  @override
  String get menuOpen => 'Open devtools menu';
  @override
  String get menuClose => 'Close devtools menu';

  @override
  String get close => 'Close';
  @override
  String get clear => 'Clear';
  @override
  String get copy => 'Copy';
  @override
  String get copied => 'Copied';
  @override
  String get share => 'Share';
  @override
  String get search => 'Search';
  @override
  String get all => 'All';
  @override
  String get none => 'None';

  @override
  String get networkEmpty => 'No requests captured yet.';
  @override
  String get networkSearchHint => 'Search URL, method or status';
  @override
  String get filterErrors => 'Errors only';
  @override
  String get overview => 'Overview';
  @override
  String get request => 'Request';
  @override
  String get response => 'Response';
  @override
  String get url => 'URL';
  @override
  String get method => 'Method';
  @override
  String get status => 'Status';
  @override
  String get duration => 'Duration';
  @override
  String get size => 'Size';
  @override
  String get started => 'Started';
  @override
  String get finished => 'Finished';
  @override
  String get source => 'Captured by';
  @override
  String get headers => 'Headers';
  @override
  String get body => 'Body';
  @override
  String get noBody => 'No body';
  @override
  String get noHeaders => 'No headers';
  @override
  String get copyCurl => 'Copy as cURL';
  @override
  String get curlCopied => 'cURL copied';
  @override
  String get copyUrl => 'Copy URL';
  @override
  String get urlCopied => 'URL copied';
  @override
  String get pending => 'Pending';
  @override
  String get failed => 'Failed';
  @override
  String get bodyTruncated => 'Body truncated';
  @override
  String get headersMaskedNote => 'Sensitive headers are masked';
  @override
  String get error => 'Error';
  @override
  String get copyBody => 'Copy body';
  @override
  String get bodyCopied => 'Body copied';
  @override
  String requestCount(int count) => count == 1 ? '1 request' : '$count requests';

  @override
  String get logsEmpty => 'No logs yet.';
  @override
  String get logsSearchHint => 'Search logs';
  @override
  String get allTags => 'All tags';
  @override
  String get logsCaptureConsole => 'Capture console output';
  @override
  String get logsCaptureConsoleHint =>
      'debugPrint, print and Flutter errors. Off by default, nothing is buffered when off.';
  @override
  String get logsBuildInfo => 'Build Information';
  @override
  String get logsFilters => 'Filters';
  @override
  String get logsMuteHint => 'Mute: text or /regex/ then Enter';
  @override
  String get sourceApp => 'App logs';
  @override
  String get sourceConsole => 'Console';
  @override
  String get sourceFlutterErrors => 'Flutter errors';
  @override
  String get stackTrace => 'Stack trace';
  @override
  String get copyAll => 'Copy all';
  @override
  String get logsCopied => 'Logs copied';
  @override
  String get shareAll => 'Share logs';
  @override
  String levelName(LogLevel level) => switch (level) {
    LogLevel.verbose => 'Verbose',
    LogLevel.debug => 'Debug',
    LogLevel.info => 'Info',
    LogLevel.warning => 'Warning',
    LogLevel.error => 'Error',
  };
  @override
  String logCount(int count) => count == 1 ? '1 entry' : '$count entries';

  @override
  String get dbTitle => 'Database inspector';
  @override
  String get dbIntro => 'Browse SQLite databases and SharedPreferences registered with db_lens.';
  @override
  String get dbOpenInspector => 'Open inspector';
  @override
  String get dbOpenBrowser => 'Open full browser';
  @override
  String get dbHintRegister => 'Nothing to show? Register sources with DbLens.register(...) first.';

  @override
  String get xrayShowBadges => 'Show ID badges on screen';
  @override
  String get xrayShowBadgesHint => 'Color-coded badges over every actionable widget.';
  @override
  String get xrayRescan => 'Rescan';
  @override
  String get xrayTotal => 'Total';
  @override
  String get xrayHasId => 'Has ID';
  @override
  String get xrayMissingId => 'Missing ID';
  @override
  String get xraySearchHint => 'Search id, widget or label';
  @override
  String get xrayEmpty => 'No widgets found. Turn on badges or rescan.';
  @override
  String get xrayCopyId => 'Copy ID';
  @override
  String get xrayWidget => 'Widget';
  @override
  String get xrayScreen => 'Screen';
  @override
  String get xrayLabel => 'Label';
  @override
  String get xrayIdType => 'Identifier';
  @override
  String get xraySuggested => 'Suggested ID';
  @override
  String get xrayBounds => 'Bounds';
  @override
  String get xrayNoId => 'No identifier. Add one with the suggested ID or run the generator.';
  @override
  String xrayCopiedToast(String id) => "Copied '$id'";
  @override
  String get xrayQuickOn => 'Xray badges on';
  @override
  String get xrayQuickOff => 'Xray badges off';
  @override
  String get xrayItemHint => 'Tap: toggle badges. Long-press: inventory.';
  @override
  String get xrayScopeNote =>
      'Lists the widgets currently built. Long lists build rows lazily, so rows you have not scrolled to are not included: scroll, then Rescan.';
  @override
  String xrayOffScreenCount(int count) => '$count off screen (built, not visible)';
  @override
  String get xrayOffScreen => 'Off screen';
  @override
  String get xrayShowAllWidgets => 'Show all widgets';
  @override
  String get xrayShowAllWidgetsHint =>
      'Also list Text and other non-actionable widgets so you can select them.';
  @override
  String xraySelectedCount(int count) => '$count selected';
  @override
  String get xrayClearSelection => 'Clear selection';
  @override
  String get xraySelectForGeneration => 'Select for generation';
  @override
  String get xrayUnselect => 'Unselect';
  @override
  String get xraySelectRow => 'Select for generation';
  @override
  String get xrayExportSelection => 'Export selection';
  @override
  String get xraySelectionCopy => 'Copy selection JSON';
  @override
  String get xraySelectionCopied => 'Selection copied';
  @override
  String get xraySelectionShare => 'Share selection';
  @override
  String get xraySelectionSave => 'Save selection to file';
  @override
  String xraySelectionSaved(String path) => 'Selection saved: $path';
  @override
  String get xraySelectionSaveFailed => 'Could not save the selection';
  @override
  String get xraySelectionNothing => 'Select at least one widget first';
  @override
  String get xraySource => 'Source';
  @override
  String get xraySourceUnknown =>
      'Not available (needs a debug build with --track-widget-creation); matched by screen, type and label';
  @override
  String get xrayLocate => 'Show on screen';
  @override
  String get xrayLocateBack => 'Back to Xray';
  @override
  String get xrayA11yHint => 'No id possible (built by Flutter). Accessibility label';
  @override
  String get xrayLocateOnlyHint =>
      'Locate only: no widget in your source maps to it, so an id cannot be injected';
  @override
  String xraySelectionNoSource(int count) =>
      '$count without a source location - the generator may not find ${count == 1 ? 'it' : 'them'}';
  @override
  String get xrayLocateScrolledOut =>
      'This widget is scrolled out of a list, so it is not built right now and cannot be highlighted. Scroll to it, or scroll back by hand and Rescan.';
  @override
  String get xrayLocateScrollTo => 'Scroll to it';
  @override
  String get xrayLocateSelect => 'Select';
  @override
  String get xrayLocateSelected => 'Selected';
  @override
  String get xrayLocateScrolled => 'Scrolled into view';
  @override
  String get xrayLocateOffScreen =>
      'This widget is built but out of view, and it could not be scrolled into view.';
  @override
  String get xrayLocateGone =>
      'This widget is gone: the page changed or it was rebuilt. Rescan to refresh the list.';
  @override
  String get xrayLocateCovered =>
      'This widget is behind a dialog, sheet or menu that is open. Close that first.';
  @override
  String get xrayLayerPage => 'Page';
  @override
  String get xrayLayerDialog => 'Dialog';
  @override
  String get xrayLayerSheet => 'Bottom sheet';
  @override
  String get xrayLayerMenu => 'Menu';
  @override
  String get xrayLayerDrawer => 'Drawer';
  @override
  String get xrayLayerSnackbar => 'Snackbar';
  @override
  String get xrayLayerBanner => 'Banner';
  @override
  String get xrayLayerTooltip => 'Tooltip';
  @override
  String get xrayLayerCovered => 'Hidden behind another widget or an open dialog (not tappable)';
  @override
  String get xrayRename => 'Rename ID';
  @override
  String get xrayRenameTitle => 'Custom ID';
  @override
  String get xrayRenameField => 'ID (snake_case)';
  @override
  String get xrayRenameSave => 'Save';
  @override
  String get xrayRenameCancel => 'Cancel';
  @override
  String get xrayRenameReset => 'Reset to suggested';
  @override
  String get xrayCustomBadge => 'custom';
  @override
  String get xrayIdValid => 'Valid ID';
  @override
  String get xrayIdEmpty => 'The ID cannot be empty.';
  @override
  String get xrayIdSpaces => 'No spaces: use underscores.';
  @override
  String get xrayIdUppercase => 'Use lowercase letters only.';
  @override
  String get xrayIdLeadingDigit => 'Cannot start with a digit.';
  @override
  String get xrayIdInvalidChars => 'Only a-z, 0-9 and underscore are allowed.';
  @override
  String get xrayIdUnderscores => 'No leading, trailing or double underscores.';
  @override
  String get xrayIdTooLong => 'Too long (80 characters at most).';
  @override
  String get xrayIdClash =>
      'Another ID in the selection or scan is already the same; the export adds a numeric suffix.';
  @override
  String get xrayNaming => 'Naming';
  @override
  String get xrayNamingTitle => 'Naming template';
  @override
  String get xrayNamingField => 'Template';
  @override
  String get xrayNamingPlaceholders => 'Placeholders: {screen} {file} {widget} {label} {index}';
  @override
  String get xrayNamingPreview => 'Preview';
  @override
  String get xrayNamingPreviewNone => 'Scan a screen to see a preview.';
  @override
  String get xrayNamingReset => 'Reset to default';
  @override
  String get xrayNamingApply => 'Apply';
  @override
  String get xrayNamingKeeps => 'IDs you renamed by hand are kept.';
  @override
  String get xrayNamingUnknown => 'Unknown placeholder';

  @override
  String get logsMore => 'More';
  @override
  String get reportShare => 'Share report';
  @override
  String get reportCopy => 'Copy report';
  @override
  String get reportSave => 'Save report';
  @override
  String get reportCopied => 'Report copied';
  @override
  String reportSaved(String path) => 'Report saved: $path';
  @override
  String get reportSaveFailed => 'Could not save the report';
  @override
  String get logFiles => 'Log files';
  @override
  String get logFilesEmpty => 'No log files yet.';
  @override
  String get logFilesDisabled =>
      'File logging is off. Set LogsConfig(enableFileLog: true) to keep logs across restarts.';
  @override
  String get logFileCopied => 'File content copied';
  @override
  String get logFileShare => 'Share file';
  @override
  String get logFilesDelete => 'Delete log files';
  @override
  String get logFileReadFailed => 'Could not read this file.';

  @override
  String get valueTypesShow => 'Show value types';
  @override
  String get valueTypesHide => 'Hide value types';
  @override
  String valueOpaqueHint(String type) =>
      '$type has no readable fields. Add toJson() or use freezed / Equatable to see them.';

  @override
  String get tabRouter => 'Router';
  @override
  String get routerNotInstalled =>
      'Router inspector is off. Add DevtoolsNavigatorObserver() to MaterialApp.navigatorObservers.';
  @override
  String get routerEmpty => 'No routes recorded yet.';
  @override
  String get routerStack => 'Stack';
  @override
  String get routerHistory => 'History';
  @override
  String get routerSearchHint => 'Search route, param or value';
  @override
  String get routerCurrent => 'Current';
  @override
  String get routerHistoryEmpty => 'No matching events.';
  @override
  String get routerPathParams => 'Path params';
  @override
  String get routerQueryParams => 'Query params';
  @override
  String get routerArguments => 'Arguments';
  @override
  String get routerExtra => 'Extra';
  @override
  String get routerNoValues => 'No parsed values for this route.';
  @override
  String get routerRoute => 'Route';
  @override
  String get routerLocation => 'Path / URI';
  @override
  String get routerEvent => 'Event';
  @override
  String get routerDepthLabel => 'Depth';
  @override
  String get routerTime => 'Time';
  @override
  String get routerPrevious => 'Previous';
  @override
  String get routerNavigator => 'Navigator';
  @override
  String get routerRouteType => 'Route type';
  @override
  String get routerCopyName => 'Copy route name';
  @override
  String get routerNameCopied => 'Route name copied';
  @override
  String get routerCopyEntry => 'Copy route details';
  @override
  String get routerEntryCopied => 'Route details copied';
  @override
  String get routerClearHistory => 'Clear history';
  @override
  String routerEventName(RouteEventType type) => switch (type) {
    RouteEventType.push => 'Push',
    RouteEventType.pop => 'Pop',
    RouteEventType.replace => 'Replace',
    RouteEventType.remove => 'Remove',
  };
  @override
  String routerDepth(int depth) => 'Depth $depth';
  @override
  String routerRouteCount(int count) => count == 1 ? '1 route' : '$count routes';
  @override
  String routerEventCount(int count) => count == 1 ? '1 event' : '$count events';

  @override
  String get tabSimulation => 'Simulation';
  @override
  String get simMaster => 'Network simulation';
  @override
  String get simMasterHint => 'Alter requests to test slow or broken networks. Off by default.';
  @override
  String get simActiveBanner => 'Simulation is ON: requests are being altered.';
  @override
  String get simReset => 'Reset all';
  @override
  String get simSummaryTitle => 'Now';
  @override
  String get simSummaryOff => 'Simulation is off. Requests are untouched.';
  @override
  String get simSummaryNone => 'On, but no rule is enabled.';
  @override
  String get simSummaryOffline => 'Offline';
  @override
  String simSummaryDelay(int ms, int jitterMs) =>
      jitterMs > 0 ? 'Delay $ms ms ± $jitterMs' : 'Delay $ms ms';
  @override
  String simSummaryError(SimErrorKind kind, int statusCode) =>
      'Forced ${kind == SimErrorKind.status ? '$statusCode' : simErrorKindLabel(kind).toLowerCase()}';
  @override
  String simSummaryMock(int statusCode) => 'Mock $statusCode';
  @override
  String get simFail => 'Fail the connection';
  @override
  String get simFailHint => 'The request never gets an answer.';
  @override
  String get simRespond => 'Answer with a response';
  @override
  String get simRespondHint => 'Any status, with your own body. Nothing is sent.';
  @override
  String get simEffectTitle => 'When a request happens';
  @override
  String get simPassThrough => 'Let it through';
  @override
  String get simPassThroughHint => 'The request goes out for real.';
  @override
  String get simDelayIgnored => 'Not applied: an offline request never leaves.';
  @override
  String get simIdleBanner => 'Simulation is on, but nothing is changed yet.';
  @override
  String simMatched(String pattern) => 'matched $pattern';
  @override
  String simSummaryRules(int count) => count == 1 ? '1 endpoint rule' : '\$count endpoint rules';
  @override
  String get simRuleAdded => 'Rule added.';
  @override
  String get simRuleAddedOff => 'Rule added — turn Simulation on to use it.';
  @override
  String get simSimulateThis => 'Simulate this endpoint';
  @override
  String get simRulesTitle => 'Endpoint rules';
  @override
  String get simRulesEmpty => 'No endpoint rules. The settings below apply to every request.';
  @override
  String get simAddRule => 'Add rule';
  @override
  String get simGlobalTitle => 'Everything else';
  @override
  String get simGlobalHint => 'Used when no rule above matches.';
  @override
  String get simRuleDelete => 'Delete rule';
  @override
  String get simRuleMoveUp => 'Move up';
  @override
  String get simRuleMoveDown => 'Move down';
  @override
  String get simRuleTitle => 'Endpoint rule';
  @override
  String get simRulePattern => 'URL pattern';
  @override
  String get simRulePatternHint =>
      'Starts with / = any host. * matches anything. Query and port are ignored.';
  @override
  String get simRuleMethod => 'Method';
  @override
  String get simMethodAny => 'Any';
  @override
  String get simRuleSave => 'Save';
  @override
  String get simRuleCancel => 'Cancel';
  @override
  String get simOffline => 'Offline';
  @override
  String get simOfflineHint => 'Every request fails at once, as with no connectivity.';
  @override
  String get simLoss => 'Packet loss';
  @override
  String get simLossHint => 'Drop a share of requests at random; the rest go on as chosen.';
  @override
  String get simLossPercent => 'Drop (%)';
  @override
  String simLossTally(int dropped, int considered) => 'Dropped $dropped of $considered so far';
  @override
  String get simDelay => 'Delay';
  @override
  String get simDelayHint => 'Latency added before each request goes out.';
  @override
  String get simPresetSlow3g => 'Slow 3G';
  @override
  String get simPreset2g => '2G';
  @override
  String get simPresetEdge => 'Edge';
  @override
  String get simPreset3g => '3G';
  @override
  String get simPreset4g => '4G';
  @override
  String get simPresetWifi => 'Wi-Fi';
  @override
  String get simPreset500 => '500 ms';
  @override
  String get simPreset2s => '2 s';
  @override
  String get simDelayMs => 'Delay (ms)';
  @override
  String get simJitterMs => 'Jitter ± (ms)';
  @override
  String get simError => 'Force error';
  @override
  String get simErrorHint => 'Fail every request with the chosen error.';
  @override
  String simErrorKindLabel(SimErrorKind kind) => switch (kind) {
    SimErrorKind.connectionTimeout => 'Connection timeout',
    SimErrorKind.receiveTimeout => 'Receive timeout',
    SimErrorKind.connectionRefused => 'Connection refused',
    SimErrorKind.noRoute => 'No route',
    SimErrorKind.status => 'Status code',
  };
  @override
  String get simErrorStatusCode => 'Status code';
  @override
  String get simErrorBody => 'Response body (optional)';
  @override
  String get simMock => 'Mock response';
  @override
  String get simMockHint => 'Answer every request with your own response. Nothing is sent.';
  @override
  String get simMockStatus => 'Status code';
  @override
  String get simMockHeaders => 'Headers (optional)';
  @override
  String get simMockHeadersHint => 'One per line, Name: value';
  @override
  String get simMockBody => 'JSON body';
  @override
  String get simJsonValid => 'Valid JSON';
  @override
  String simJsonInvalid(String message) => 'Invalid JSON: $message';
  @override
  String simHeaderInvalid(String line) => 'Header line needs "Name: value": $line';
  @override
  String get simStatusInvalid => 'Status must be 100 to 599';
  @override
  String get simNotApplied => 'Not applied until fixed.';
  @override
  String get simExclusiveNote => 'Force error and Mock response cannot both be on.';
  @override
  String get simBadge => 'SIM';
  @override
  String simDelayed(int ms) => 'delayed $ms ms';
  @override
  String simOutcomeLabel(SimOutcome outcome, int? statusCode) => switch (outcome) {
    SimOutcome.none => '',
    SimOutcome.offline => 'offline',
    SimOutcome.connectionTimeout => 'forced connection timeout',
    SimOutcome.receiveTimeout => 'forced receive timeout',
    SimOutcome.connectionRefused => 'forced connection refused',
    SimOutcome.noRoute => 'forced no route',
    SimOutcome.status => 'forced ${statusCode ?? ''}'.trim(),
    SimOutcome.mock => 'mocked ${statusCode ?? ''}'.trim(),
  };
  @override
  String get simRuleApplied => 'Rule applied';
  @override
  String get simNoteSimulated =>
      'Simulated by Network Simulation. This result is not real: it did not come from the server.';
}

/// Indonesian.
class DevtoolsStringsId extends DevtoolsStrings {
  const DevtoolsStringsId();

  @override
  String get tabNetwork => 'Jaringan';
  @override
  String get tabLogs => 'Log';
  @override
  String get tabDb => 'DB';
  @override
  String get tabXray => 'Xray';
  @override
  String get menuOpen => 'Buka menu devtools';
  @override
  String get menuClose => 'Tutup menu devtools';

  @override
  String get close => 'Tutup';
  @override
  String get clear => 'Bersihkan';
  @override
  String get copy => 'Salin';
  @override
  String get copied => 'Tersalin';
  @override
  String get share => 'Bagikan';
  @override
  String get search => 'Cari';
  @override
  String get all => 'Semua';
  @override
  String get none => 'Tidak ada';

  @override
  String get networkEmpty => 'Belum ada request yang tertangkap.';
  @override
  String get networkSearchHint => 'Cari URL, method, atau status';
  @override
  String get filterErrors => 'Hanya error';
  @override
  String get overview => 'Ringkasan';
  @override
  String get request => 'Request';
  @override
  String get response => 'Response';
  @override
  String get url => 'URL';
  @override
  String get method => 'Method';
  @override
  String get status => 'Status';
  @override
  String get duration => 'Durasi';
  @override
  String get size => 'Ukuran';
  @override
  String get started => 'Mulai';
  @override
  String get finished => 'Selesai';
  @override
  String get source => 'Ditangkap oleh';
  @override
  String get headers => 'Header';
  @override
  String get body => 'Body';
  @override
  String get noBody => 'Tidak ada body';
  @override
  String get noHeaders => 'Tidak ada header';
  @override
  String get copyCurl => 'Salin sebagai cURL';
  @override
  String get curlCopied => 'cURL tersalin';
  @override
  String get copyUrl => 'Salin URL';
  @override
  String get urlCopied => 'URL tersalin';
  @override
  String get pending => 'Menunggu';
  @override
  String get failed => 'Gagal';
  @override
  String get bodyTruncated => 'Body dipotong';
  @override
  String get headersMaskedNote => 'Header sensitif disamarkan';
  @override
  String get error => 'Error';
  @override
  String get copyBody => 'Salin body';
  @override
  String get bodyCopied => 'Body tersalin';
  @override
  String requestCount(int count) => '$count request';

  @override
  String get logsEmpty => 'Belum ada log.';
  @override
  String get logsSearchHint => 'Cari log';
  @override
  String get allTags => 'Semua tag';
  @override
  String get logsCaptureConsole => 'Tangkap output console';
  @override
  String get logsCaptureConsoleHint =>
      'debugPrint, print, dan error Flutter. Mati secara default, saat mati tidak ada yang disimpan.';
  @override
  String get logsBuildInfo => 'Informasi Build';
  @override
  String get logsFilters => 'Filter';
  @override
  String get logsMuteHint => 'Sembunyikan: teks atau /regex/ lalu Enter';
  @override
  String get sourceApp => 'Log aplikasi';
  @override
  String get sourceConsole => 'Console';
  @override
  String get sourceFlutterErrors => 'Error Flutter';
  @override
  String get stackTrace => 'Stack trace';
  @override
  String get copyAll => 'Salin semua';
  @override
  String get logsCopied => 'Log tersalin';
  @override
  String get shareAll => 'Bagikan log';
  @override
  String levelName(LogLevel level) => switch (level) {
    LogLevel.verbose => 'Verbose',
    LogLevel.debug => 'Debug',
    LogLevel.info => 'Info',
    LogLevel.warning => 'Peringatan',
    LogLevel.error => 'Error',
  };
  @override
  String logCount(int count) => '$count entri';

  @override
  String get dbTitle => 'Inspektur database';
  @override
  String get dbIntro => 'Lihat database SQLite dan SharedPreferences yang didaftarkan ke db_lens.';
  @override
  String get dbOpenInspector => 'Buka inspektur';
  @override
  String get dbOpenBrowser => 'Buka browser penuh';
  @override
  String get dbHintRegister => 'Kosong? Daftarkan sumber data dulu dengan DbLens.register(...).';

  @override
  String get xrayShowBadges => 'Tampilkan badge ID di layar';
  @override
  String get xrayShowBadgesHint => 'Badge berwarna di setiap widget yang bisa diaksi.';
  @override
  String get xrayRescan => 'Pindai ulang';
  @override
  String get xrayTotal => 'Total';
  @override
  String get xrayHasId => 'Punya ID';
  @override
  String get xrayMissingId => 'Tanpa ID';
  @override
  String get xraySearchHint => 'Cari id, widget, atau label';
  @override
  String get xrayEmpty => 'Widget tidak ditemukan. Nyalakan badge atau pindai ulang.';
  @override
  String get xrayCopyId => 'Salin ID';
  @override
  String get xrayWidget => 'Widget';
  @override
  String get xrayScreen => 'Layar';
  @override
  String get xrayLabel => 'Label';
  @override
  String get xrayIdType => 'Identifier';
  @override
  String get xraySuggested => 'ID usulan';
  @override
  String get xrayBounds => 'Posisi';
  @override
  String get xrayNoId => 'Belum ada identifier. Pakai ID usulan atau jalankan generator.';
  @override
  String xrayCopiedToast(String id) => "'$id' tersalin";
  @override
  String get xrayQuickOn => 'Badge Xray aktif';
  @override
  String get xrayQuickOff => 'Badge Xray mati';
  @override
  String get xrayItemHint => 'Ketuk: nyala/mati badge. Tekan lama: inventaris.';
  @override
  String get xrayScopeNote =>
      'Menampilkan widget yang sedang dibangun. Daftar panjang dibangun bertahap, jadi baris yang belum digulir tidak ikut: gulir, lalu Pindai ulang.';
  @override
  String xrayOffScreenCount(int count) => '$count di luar layar (sudah dibangun, tidak terlihat)';
  @override
  String get xrayOffScreen => 'Di luar layar';
  @override
  String get xrayShowAllWidgets => 'Tampilkan semua widget';
  @override
  String get xrayShowAllWidgetsHint =>
      'Tampilkan juga Text dan widget non-aksi lain agar bisa dipilih.';
  @override
  String xraySelectedCount(int count) => '$count dipilih';
  @override
  String get xrayClearSelection => 'Hapus pilihan';
  @override
  String get xraySelectForGeneration => 'Pilih untuk generate';
  @override
  String get xrayUnselect => 'Batalkan pilihan';
  @override
  String get xraySelectRow => 'Pilih untuk generate';
  @override
  String get xrayExportSelection => 'Ekspor pilihan';
  @override
  String get xraySelectionCopy => 'Salin JSON pilihan';
  @override
  String get xraySelectionCopied => 'Pilihan tersalin';
  @override
  String get xraySelectionShare => 'Bagikan pilihan';
  @override
  String get xraySelectionSave => 'Simpan pilihan ke file';
  @override
  String xraySelectionSaved(String path) => 'Pilihan disimpan: $path';
  @override
  String get xraySelectionSaveFailed => 'Pilihan gagal disimpan';
  @override
  String get xraySelectionNothing => 'Pilih minimal satu widget dulu';
  @override
  String get xraySource => 'Sumber';
  @override
  String get xraySourceUnknown =>
      'Tidak tersedia (butuh build debug dengan --track-widget-creation); dicocokkan lewat layar, tipe, dan label';
  @override
  String get xrayLocate => 'Tampilkan di layar';
  @override
  String get xrayLocateBack => 'Kembali ke Xray';
  @override
  String get xrayA11yHint => 'Tidak bisa diberi id (dibuat Flutter). Label aksesibilitas';
  @override
  String get xrayLocateOnlyHint =>
      'Hanya bisa dilokasikan: tidak ada widget di source Anda yang cocok, jadi id tidak bisa disuntikkan';
  @override
  String xraySelectionNoSource(int count) =>
      '$count tanpa lokasi sumber - generator mungkin tidak menemukannya';
  @override
  String get xrayLocateScrolledOut =>
      'Widget ini tergulir keluar dari daftar sehingga sedang tidak dibangun dan tidak bisa disorot. Gulir ke sana, atau gulir kembali manual lalu Pindai ulang.';
  @override
  String get xrayLocateScrollTo => 'Gulir ke sana';
  @override
  String get xrayLocateSelect => 'Pilih';
  @override
  String get xrayLocateSelected => 'Terpilih';
  @override
  String get xrayLocateScrolled => 'Digulir ke area terlihat';
  @override
  String get xrayLocateOffScreen =>
      'Widget ini sudah dibangun tapi di luar layar, dan tidak bisa digulir ke area terlihat.';
  @override
  String get xrayLocateGone =>
      'Widget ini sudah tidak ada: halaman berubah atau widget dibangun ulang. Pindai ulang untuk menyegarkan daftar.';
  @override
  String get xrayLocateCovered =>
      'Widget ini ada di balik dialog, sheet, atau menu yang sedang terbuka. Tutup dulu.';
  @override
  String get xrayLayerPage => 'Halaman';
  @override
  String get xrayLayerDialog => 'Dialog';
  @override
  String get xrayLayerSheet => 'Bottom sheet';
  @override
  String get xrayLayerMenu => 'Menu';
  @override
  String get xrayLayerDrawer => 'Drawer';
  @override
  String get xrayLayerSnackbar => 'Snackbar';
  @override
  String get xrayLayerBanner => 'Banner';
  @override
  String get xrayLayerTooltip => 'Tooltip';
  @override
  String get xrayLayerCovered =>
      'Tertutup widget lain atau dialog yang terbuka (tidak bisa disentuh)';
  @override
  String get xrayRename => 'Ubah ID';
  @override
  String get xrayRenameTitle => 'ID kustom';
  @override
  String get xrayRenameField => 'ID (snake_case)';
  @override
  String get xrayRenameSave => 'Simpan';
  @override
  String get xrayRenameCancel => 'Batal';
  @override
  String get xrayRenameReset => 'Kembalikan ke saran';
  @override
  String get xrayCustomBadge => 'kustom';
  @override
  String get xrayIdValid => 'ID valid';
  @override
  String get xrayIdEmpty => 'ID tidak boleh kosong.';
  @override
  String get xrayIdSpaces => 'Tanpa spasi: pakai garis bawah.';
  @override
  String get xrayIdUppercase => 'Gunakan huruf kecil saja.';
  @override
  String get xrayIdLeadingDigit => 'Tidak boleh diawali angka.';
  @override
  String get xrayIdInvalidChars => 'Hanya a-z, 0-9, dan garis bawah yang boleh.';
  @override
  String get xrayIdUnderscores => 'Tanpa garis bawah di awal, akhir, atau ganda.';
  @override
  String get xrayIdTooLong => 'Terlalu panjang (maksimal 80 karakter).';
  @override
  String get xrayIdClash =>
      'ID lain di pilihan atau hasil pindai sudah sama; ekspor akan menambah akhiran angka.';
  @override
  String get xrayNaming => 'Penamaan';
  @override
  String get xrayNamingTitle => 'Templat penamaan';
  @override
  String get xrayNamingField => 'Templat';
  @override
  String get xrayNamingPlaceholders => 'Placeholder: {screen} {file} {widget} {label} {index}';
  @override
  String get xrayNamingPreview => 'Pratinjau';
  @override
  String get xrayNamingPreviewNone => 'Pindai layar untuk melihat pratinjau.';
  @override
  String get xrayNamingReset => 'Kembalikan ke bawaan';
  @override
  String get xrayNamingApply => 'Terapkan';
  @override
  String get xrayNamingKeeps => 'ID yang Anda ubah manual tetap dipertahankan.';
  @override
  String get xrayNamingUnknown => 'Placeholder tidak dikenal';

  @override
  String get logsMore => 'Lainnya';
  @override
  String get reportShare => 'Bagikan laporan';
  @override
  String get reportCopy => 'Salin laporan';
  @override
  String get reportSave => 'Simpan laporan';
  @override
  String get reportCopied => 'Laporan tersalin';
  @override
  String reportSaved(String path) => 'Laporan disimpan: $path';
  @override
  String get reportSaveFailed => 'Laporan gagal disimpan';
  @override
  String get logFiles => 'File log';
  @override
  String get logFilesEmpty => 'Belum ada file log.';
  @override
  String get logFilesDisabled =>
      'Log ke file mati. Atur LogsConfig(enableFileLog: true) agar log tersimpan setelah aplikasi ditutup.';
  @override
  String get logFileCopied => 'Isi file tersalin';
  @override
  String get logFileShare => 'Bagikan file';
  @override
  String get logFilesDelete => 'Hapus file log';
  @override
  String get logFileReadFailed => 'File ini tidak bisa dibaca.';

  @override
  String get valueTypesShow => 'Tampilkan tipe nilai';
  @override
  String get valueTypesHide => 'Sembunyikan tipe nilai';
  @override
  String valueOpaqueHint(String type) =>
      '$type tidak punya field yang bisa dibaca. Tambahkan toJson() atau pakai freezed / Equatable agar terlihat.';

  @override
  String get tabRouter => 'Router';
  @override
  String get routerNotInstalled =>
      'Router inspector belum aktif. Tambahkan DevtoolsNavigatorObserver() ke MaterialApp.navigatorObservers.';
  @override
  String get routerEmpty => 'Belum ada rute yang tercatat.';
  @override
  String get routerStack => 'Stack';
  @override
  String get routerHistory => 'Riwayat';
  @override
  String get routerSearchHint => 'Cari rute, parameter, atau nilai';
  @override
  String get routerCurrent => 'Aktif';
  @override
  String get routerHistoryEmpty => 'Tidak ada kejadian yang cocok.';
  @override
  String get routerPathParams => 'Parameter path';
  @override
  String get routerQueryParams => 'Parameter query';
  @override
  String get routerArguments => 'Argumen';
  @override
  String get routerExtra => 'Extra';
  @override
  String get routerNoValues => 'Rute ini tidak punya nilai hasil parsing.';
  @override
  String get routerRoute => 'Rute';
  @override
  String get routerLocation => 'Path / URI';
  @override
  String get routerEvent => 'Kejadian';
  @override
  String get routerDepthLabel => 'Kedalaman';
  @override
  String get routerTime => 'Waktu';
  @override
  String get routerPrevious => 'Sebelumnya';
  @override
  String get routerNavigator => 'Navigator';
  @override
  String get routerRouteType => 'Tipe rute';
  @override
  String get routerCopyName => 'Salin nama rute';
  @override
  String get routerNameCopied => 'Nama rute tersalin';
  @override
  String get routerCopyEntry => 'Salin detail rute';
  @override
  String get routerEntryCopied => 'Detail rute tersalin';
  @override
  String get routerClearHistory => 'Hapus riwayat';
  @override
  String routerEventName(RouteEventType type) => switch (type) {
    RouteEventType.push => 'Push',
    RouteEventType.pop => 'Pop',
    RouteEventType.replace => 'Ganti',
    RouteEventType.remove => 'Hapus',
  };
  @override
  String routerDepth(int depth) => 'Kedalaman $depth';
  @override
  String routerRouteCount(int count) => '$count rute';
  @override
  String routerEventCount(int count) => '$count kejadian';

  @override
  String get tabSimulation => 'Simulasi';
  @override
  String get simMaster => 'Simulasi jaringan';
  @override
  String get simMasterHint =>
      'Ubah request untuk menguji jaringan lambat atau rusak. Mati secara bawaan.';
  @override
  String get simActiveBanner => 'Simulasi AKTIF: request sedang diubah.';
  @override
  String get simReset => 'Reset semua';
  @override
  String get simSummaryTitle => 'Saat ini';
  @override
  String get simSummaryOff => 'Simulasi mati. Request tidak diubah.';
  @override
  String get simSummaryNone => 'Aktif, tetapi belum ada aturan yang dinyalakan.';
  @override
  String get simSummaryOffline => 'Offline';
  @override
  String simSummaryDelay(int ms, int jitterMs) =>
      jitterMs > 0 ? 'Tunda $ms ms ± $jitterMs' : 'Tunda $ms ms';
  @override
  String simSummaryError(SimErrorKind kind, int statusCode) =>
      'Paksa ${kind == SimErrorKind.status ? '$statusCode' : simErrorKindLabel(kind).toLowerCase()}';
  @override
  String simSummaryMock(int statusCode) => 'Mock $statusCode';
  @override
  String get simFail => 'Gagalkan koneksinya';
  @override
  String get simFailHint => 'Request tidak pernah dapat jawaban.';
  @override
  String get simRespond => 'Jawab dengan response';
  @override
  String get simRespondHint => 'Status apa pun, dengan body buatanmu. Tidak ada yang dikirim.';
  @override
  String get simEffectTitle => 'Kalau ada request';
  @override
  String get simPassThrough => 'Biarkan lewat';
  @override
  String get simPassThroughHint => 'Request dikirim sungguhan.';
  @override
  String get simDelayIgnored => 'Tidak dipakai: request offline tidak pernah berangkat.';
  @override
  String get simIdleBanner => 'Simulasi aktif, tapi belum ada yang diubah.';
  @override
  String simMatched(String pattern) => 'cocok $pattern';
  @override
  String simSummaryRules(int count) => '\$count aturan endpoint';
  @override
  String get simRuleAdded => 'Aturan ditambahkan.';
  @override
  String get simRuleAddedOff => 'Aturan ditambahkan — nyalakan Simulation untuk memakainya.';
  @override
  String get simSimulateThis => 'Simulasikan endpoint ini';
  @override
  String get simRulesTitle => 'Aturan per endpoint';
  @override
  String get simRulesEmpty =>
      'Belum ada aturan per endpoint. Setelan di bawah berlaku untuk semua request.';
  @override
  String get simAddRule => 'Tambah aturan';
  @override
  String get simGlobalTitle => 'Selain itu';
  @override
  String get simGlobalHint => 'Dipakai kalau tidak ada aturan di atas yang cocok.';
  @override
  String get simRuleDelete => 'Hapus aturan';
  @override
  String get simRuleMoveUp => 'Naikkan';
  @override
  String get simRuleMoveDown => 'Turunkan';
  @override
  String get simRuleTitle => 'Aturan endpoint';
  @override
  String get simRulePattern => 'Pola URL';
  @override
  String get simRulePatternHint =>
      'Diawali / = host apa pun. * cocok apa saja. Query dan port diabaikan.';
  @override
  String get simRuleMethod => 'Method';
  @override
  String get simMethodAny => 'Semua';
  @override
  String get simRuleSave => 'Simpan';
  @override
  String get simRuleCancel => 'Batal';
  @override
  String get simOffline => 'Offline';
  @override
  String get simOfflineHint => 'Semua request langsung gagal, seperti tanpa koneksi.';
  @override
  String get simLoss => 'Packet loss';
  @override
  String get simLossHint =>
      'Jatuhkan sebagian request secara acak; sisanya lanjut seperti dipilih.';
  @override
  String get simLossPercent => 'Jatuhkan (%)';
  @override
  String simLossTally(int dropped, int considered) =>
      'Dijatuhkan $dropped dari $considered sejauh ini';
  @override
  String get simDelay => 'Tunda';
  @override
  String get simDelayHint => 'Latensi tambahan sebelum setiap request dikirim.';
  @override
  String get simPresetSlow3g => '3G lambat';
  @override
  String get simPreset2g => '2G';
  @override
  String get simPresetEdge => 'Edge';
  @override
  String get simPreset3g => '3G';
  @override
  String get simPreset4g => '4G';
  @override
  String get simPresetWifi => 'Wi-Fi';
  @override
  String get simPreset500 => '500 ms';
  @override
  String get simPreset2s => '2 dtk';
  @override
  String get simDelayMs => 'Tunda (ms)';
  @override
  String get simJitterMs => 'Jitter ± (ms)';
  @override
  String get simError => 'Paksa error';
  @override
  String get simErrorHint => 'Gagalkan setiap request dengan error yang dipilih.';
  @override
  String simErrorKindLabel(SimErrorKind kind) => switch (kind) {
    SimErrorKind.connectionTimeout => 'Timeout koneksi',
    SimErrorKind.receiveTimeout => 'Timeout terima data',
    SimErrorKind.connectionRefused => 'Koneksi ditolak',
    SimErrorKind.noRoute => 'Tidak ada rute',
    SimErrorKind.status => 'Kode status',
  };
  @override
  String get simErrorStatusCode => 'Kode status';
  @override
  String get simErrorBody => 'Isi respons (opsional)';
  @override
  String get simMock => 'Respons mock';
  @override
  String get simMockHint => 'Jawab setiap request dengan respons buatanmu. Tidak ada yang dikirim.';
  @override
  String get simMockStatus => 'Kode status';
  @override
  String get simMockHeaders => 'Header (opsional)';
  @override
  String get simMockHeadersHint => 'Satu per baris, Nama: nilai';
  @override
  String get simMockBody => 'Isi JSON';
  @override
  String get simJsonValid => 'JSON valid';
  @override
  String simJsonInvalid(String message) => 'JSON tidak valid: $message';
  @override
  String simHeaderInvalid(String line) => 'Baris header harus "Nama: nilai": $line';
  @override
  String get simStatusInvalid => 'Status harus 100 sampai 599';
  @override
  String get simNotApplied => 'Belum dipakai sampai diperbaiki.';
  @override
  String get simExclusiveNote => 'Paksa error dan Respons mock tidak bisa menyala bersamaan.';
  @override
  String get simBadge => 'SIM';
  @override
  String simDelayed(int ms) => 'ditunda $ms ms';
  @override
  String simOutcomeLabel(SimOutcome outcome, int? statusCode) => switch (outcome) {
    SimOutcome.none => '',
    SimOutcome.offline => 'offline',
    SimOutcome.connectionTimeout => 'dipaksa timeout koneksi',
    SimOutcome.receiveTimeout => 'dipaksa timeout terima data',
    SimOutcome.connectionRefused => 'dipaksa koneksi ditolak',
    SimOutcome.noRoute => 'dipaksa tanpa rute',
    SimOutcome.status => 'dipaksa ${statusCode ?? ''}'.trim(),
    SimOutcome.mock => 'di-mock ${statusCode ?? ''}'.trim(),
  };
  @override
  String get simRuleApplied => 'Aturan yang dipakai';
  @override
  String get simNoteSimulated =>
      'Disimulasikan oleh Simulasi Jaringan. Hasil ini tidak nyata: bukan dari server.';
}
