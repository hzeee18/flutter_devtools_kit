/// Private in-app debug toolkit: Network, Logs, DB (db_lens), Xray, Router and Network Simulation.
library;

// Entry point and config
export 'src/core/devtools.dart' show Devtools;
export 'src/core/devtools_config.dart';
export 'src/core/devtools_theme.dart'
    show
        DevtoolsRadius,
        DevtoolsSizes,
        DevtoolsSpacing,
        DevtoolsTextSpec,
        DevtoolsTheme,
        DevtoolsThemeScope,
        DevtoolsTypeScale;
export 'src/core/devtools_strings.dart'
    show DevtoolsStrings, DevtoolsStringsEn, DevtoolsStringsId, DevtoolsStringsScope;
export 'src/overlay/devtools_panel.dart' show DevtoolsTool;
export 'src/overlay/flutter_devtools_kit_widget.dart' show FlutterDevtoolsKit;
export 'src/overlay/radial_math.dart' show RadialMath;
export 'src/overlay/radial_menu.dart' show RadialMenu, RadialMenuItem, RadialMenuState;

// Network
export 'src/network/body_mask.dart' show BodyMask;
export 'src/network/curl_builder.dart' show CurlBuilder;
export 'src/network/dio_interceptor.dart' show DevtoolsDioInterceptor;
export 'src/network/header_masker.dart' show HeaderMasker;
export 'src/network/http_client.dart' show DevtoolsHttpClient;
export 'src/network/io_overrides.dart' show DevtoolsHttpOverrides;
export 'src/network/network_dedupe.dart' show NetworkDedupe;
export 'src/network/network_entry.dart' show NetworkEntry, NetworkSource;
export 'src/network/network_store.dart' show NetworkStore;

// Network Simulation (fault injection)
export 'src/network/sim/network_sim_store.dart' show NetworkSimStore;
export 'src/network/sim/sim_endpoint.dart' show SimEndpointRule, SimMatcher;
export 'src/network/sim/sim_plan.dart' show NetworkSimulation, SimErrors, SimOutcome, SimPlan;
export 'src/network/sim/sim_rules.dart'
    show
        SimDelayRule,
        SimEffect,
        SimErrorKind,
        SimLossRule,
        SimFailure,
        SimErrorRule,
        SimMockRule,
        SimRuleSource,
        SimRules;

// Values (shared by Router, Network and Logs)
export 'src/core/ui/devtools_value_view.dart'
    show DevtoolsTypedRow, DevtoolsTypesToggle, DevtoolsValueView;
export 'src/core/value_formatter.dart'
    show DevtoolsValueFormatter, FormattedValue, TypedLine, ValueKind;

// Logs
export 'src/logs/devtools_event_formatter.dart' show DevtoolsEventFormatter;
export 'src/logs/devtools_logger.dart' show DevtoolsLogger;
export 'src/logs/log_console_formatter.dart' show LogConsoleFormatter;
export 'src/logs/log_file_writer.dart' show LogFileWriter;
export 'src/logs/log_entry.dart' show LogEntry, LogLevel, LogSource;
export 'src/logs/log_filter.dart' show LogFilter;
export 'src/logs/log_report.dart' show LogReport;

// DB: re-export the db_lens entry points used to register sources.
export 'package:db_lens/db_lens.dart' show DbLens, DbLensConfig, DbLensThemeData;

// Xray
export 'src/xray/core/xray_catalog.dart' show XrayCatalog;
export 'src/xray/core/xray_naming.dart' show XrayNaming;
export 'src/xray/core/xray_selection.dart' show XrayMatchStrategy, XrayPick, XraySelectionDocument;
export 'src/xray/xray_source_locator.dart' show XraySourceLocation, XraySourceLocator;
export 'src/xray/core/xray_id_rules.dart' show XrayIdCheck, XrayIdProblem, XrayIdRules;
export 'src/xray/xray_controller.dart' show XrayController, XrayLocateState, XrayLocateStatus;
export 'src/xray/xray_models.dart';
export 'src/xray/xray_scanner.dart' show XrayScanner;

// Router
export 'src/router/devtools_navigator_observer.dart' show DevtoolsNavigatorObserver;
export 'src/router/route_details.dart' show RouteDetails, RouteSource, RouteStateExtractor;
export 'src/router/route_entry.dart' show RouteEntry, RouteEventType;
export 'src/router/route_filter.dart' show RouteFilter;
export 'src/router/route_parser.dart' show RouteParser;
export 'src/router/router_store.dart' show RouterStore;
