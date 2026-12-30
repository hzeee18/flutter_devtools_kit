import 'package:db_lens/db_lens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

const Key mainKey = ValueKey<String>('devtools_radial_main');
const Key scrimKey = ValueKey<String>('devtools_radial_scrim');
Key itemKey(String id) => ValueKey<String>('devtools_radial_item_$id');

Widget app({
  bool enabled = true,
  bool allowInRelease = false,
  bool? release,
  DevtoolsConfig config = const DevtoolsConfig(),
}) => FlutterDevtoolsKit(
  enabled: enabled,
  allowInRelease: allowInRelease,
  debugReleaseModeOverride: release,
  config: config,
  child: MaterialApp(
    home: Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('hello app'),
            ElevatedButton(onPressed: () {}, child: const Text('Tap me')),
            TextButton(
              key: const ValueKey<String>('has_key'),
              onPressed: () {},
              child: const Text('Keyed'),
            ),
          ],
        ),
      ),
    ),
  ),
);

/// Taps the main button and lets the 240 ms expand animation finish.
Future<void> expand(WidgetTester tester) async {
  await tester.tap(find.byKey(mainKey));
  await tester.pump(); // starts the ticker
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> collapse(WidgetTester tester) async {
  await tester.tap(find.byKey(mainKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Records what is written to the system clipboard.
List<String> mockClipboard(WidgetTester tester) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
    call,
  ) async {
    if (call.method == 'Clipboard.setData') {
      copied.add((call.arguments as Map<Object?, Object?>)['text']! as String);
    }
    return null;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return copied;
}

class _FakeSource extends LensDataSource {
  @override
  String get sourceId => 'fake';
  @override
  String get sourceName => 'Fake DB';
  @override
  SourceType get sourceType => SourceType.sqlite;
  @override
  Future<List<String>> collections() async => <String>['t'];
  @override
  Future<List<Map<String, dynamic>>> rows(String c, int l, int o) async => [];
  @override
  Future<int> count(String c) async => 0;
  @override
  Future<List<String>> columnNames(String c) async => <String>['id'];
  @override
  Future<void> updateCell(String c, String col, Object? v, Map<String, dynamic> r) async {}
  @override
  Future<List<Map<String, dynamic>>> allRows(String c) async => [];
}

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('wrapper: enabled / release behaviour', () {
    testWidgets('disabled returns the child directly (zero overhead)', (tester) async {
      await tester.pumpWidget(app(enabled: false));
      expect(find.text('hello app'), findsOneWidget);
      expect(find.byKey(mainKey), findsNothing);

      final element = tester.element(find.byType(FlutterDevtoolsKit));
      final children = <Widget>[];
      element.visitChildren((c) => children.add(c.widget));
      expect(children, hasLength(1));
      expect(children.single, isA<MaterialApp>());
      // No hooks installed either.
      expect(DevtoolsHttpOverrides.isInstalled, isFalse);
      expect(Devtools.consoleCapture.value, isFalse);
    });

    testWidgets('release mode hides it even when enabled', (tester) async {
      await tester.pumpWidget(app(release: true));
      expect(find.text('hello app'), findsOneWidget);
      expect(find.byKey(mainKey), findsNothing);
      expect(DevtoolsHttpOverrides.isInstalled, isFalse);
    });

    testWidgets('allowInRelease opts back in', (tester) async {
      await tester.pumpWidget(app(release: true, allowInRelease: true));
      await tester.pump();
      expect(find.byKey(mainKey), findsOneWidget);
    });

    testWidgets('enabled in debug shows the floating button above MaterialApp', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      expect(find.byKey(mainKey), findsOneWidget);
      expect(find.text('hello app'), findsOneWidget);
    });

    testWidgets('the app underneath stays tappable', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        FlutterDevtoolsKit(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: ElevatedButton(onPressed: () => taps++, child: const Text('Tap me')),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Tap me'));
      expect(taps, 1);
    });
  });

  group('radial menu', () {
    testWidgets('tap expands to 5 labelled items, scrim tap collapses', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      for (final id in <String>['network', 'logs', 'db', 'xray', 'router']) {
        expect(find.byKey(itemKey(id)), findsNothing, reason: 'collapsed at start');
      }

      await expand(tester);
      for (final id in <String>['network', 'logs', 'db', 'xray', 'router']) {
        expect(find.byKey(itemKey(id)), findsOneWidget, reason: '$id visible');
      }
      expect(find.byTooltip('Network'), findsOneWidget);
      expect(find.byTooltip('Logs'), findsOneWidget);
      expect(find.byTooltip('DB'), findsOneWidget);
      expect(find.byTooltip(RegExp('^Xray')), findsOneWidget);
      expect(find.byTooltip('Router'), findsOneWidget);

      await tester.tapAt(const Offset(5, 5)); // empty area = scrim
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(itemKey('network')), findsNothing);
      expect(find.byKey(scrimKey), findsNothing);
    });

    testWidgets('tapping the main button again collapses', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      await expand(tester);
      expect(find.byKey(itemKey('logs')), findsOneWidget);
      await tester.tap(find.byKey(mainKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(itemKey('logs')), findsNothing);
    });

    testWidgets('items stay fully on screen at the default (left edge) position', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      await expand(tester);
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      for (final id in <String>['network', 'logs', 'db', 'xray', 'router']) {
        final rect = tester.getRect(find.byKey(itemKey(id)));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(screen.width));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(screen.height));
      }
    });

    testWidgets('dragging collapses first and places the button freely (no snap)', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      await expand(tester);
      expect(find.byKey(itemKey('network')), findsOneWidget);

      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final start = tester.getCenter(find.byKey(mainKey));
      final target = Offset(screen.width / 2, screen.height / 2);
      await tester.drag(find.byKey(mainKey), target - start);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(itemKey('network')), findsNothing, reason: 'collapsed by drag');

      final center = tester.getCenter(find.byKey(mainKey));
      expect(center.dx, closeTo(screen.width / 2, 25), reason: 'stays in the middle');
      expect(center.dy, closeTo(screen.height / 2, 25));
      expect(Devtools.buttonOffset, isNotNull);

      // Expanding in the middle surrounds the button; everything on screen.
      await expand(tester);
      final rects = <Rect>[
        for (final id in <String>['network', 'logs', 'db', 'xray', 'router'])
          tester.getRect(find.byKey(itemKey(id))),
      ];
      for (final r in rects) {
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.top, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(screen.width));
        expect(r.bottom, lessThanOrEqualTo(screen.height));
      }
      final cx = center.dx;
      expect(rects.any((r) => r.center.dx < cx - 10), isTrue);
      expect(rects.any((r) => r.center.dx > cx + 10), isTrue);
    });

    testWidgets('dragging far past the screen is clamped fully on-screen', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      await tester.drag(find.byKey(mainKey), const Offset(5000, 5000));
      await tester.pump();
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final rect = tester.getRect(find.byKey(mainKey));
      expect(rect.right, lessThanOrEqualTo(screen.width + 0.01));
      expect(rect.bottom, lessThanOrEqualTo(screen.height + 0.01));
      await expand(tester);
      for (final id in <String>['network', 'logs', 'db', 'xray', 'router']) {
        final r = tester.getRect(find.byKey(itemKey(id)));
        expect(r.right, lessThanOrEqualTo(screen.width));
        expect(r.bottom, lessThanOrEqualTo(screen.height));
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.top, greaterThanOrEqualTo(0));
      }
    });

    testWidgets('red dot (no number): failed requests only; Logs has no dot', (tester) async {
      const networkDot = ValueKey<String>('devtools_error_dot_network');
      const logsDot = ValueKey<String>('devtools_error_dot_logs');
      await tester.pumpWidget(app());
      await tester.pump();

      // Logs always have entries, so an error there must not raise a dot.
      Devtools.logger.error('boom');
      Devtools.logger.error('boom 2');
      await tester.pump();
      await expand(tester);
      expect(find.byKey(logsDot), findsNothing);
      await collapse(tester);

      final e = Devtools.network.begin(
        source: NetworkSource.io,
        method: 'GET',
        uri: Uri.parse('https://a.test/x'),
      )!;
      Devtools.network.complete(e, statusCode: 500);
      await tester.pump();

      await expand(tester);
      expect(find.byKey(networkDot), findsOneWidget);
      expect(find.byKey(logsDot), findsNothing);
      expect(find.byKey(const ValueKey<String>('devtools_error_dot_db')), findsNothing);
      // A dot, never digits.
      expect(find.text('3'), findsNothing);
      expect(find.text('2'), findsNothing);
      expect(find.text('1'), findsNothing);
      final dot = tester.widget<Container>(
        find.descendant(of: find.byKey(networkDot), matching: find.byType(Container)).first,
      );
      expect((dot.decoration! as BoxDecoration).shape, BoxShape.circle);
      expect(
        (dot.decoration! as BoxDecoration).color,
        Devtools.config.theme?.error ?? DevtoolsTheme.dark.error,
      );
    });

    testWidgets('the main button carries one dot only: green when a tool is active', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.pump();
      const mainActive = ValueKey<String>('devtools_main_active_dot');
      expect(find.byKey(mainActive), findsNothing);

      // A failed request must not add a second dot to the main button.
      final e = Devtools.network.begin(
        source: NetworkSource.io,
        method: 'GET',
        uri: Uri.parse('https://a.test/x'),
      )!;
      Devtools.network.complete(e, statusCode: 500);
      Devtools.logger.error('boom');
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('devtools_main_error_dot')), findsNothing);
      expect(find.byKey(mainActive), findsNothing);

      Devtools.xray.toggleBadges();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(mainActive), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('devtools_main_error_dot')), findsNothing);
    });

    testWidgets('the dot can be turned off', (tester) async {
      await tester.pumpWidget(app(config: const DevtoolsConfig(showBadgeCounts: false)));
      await tester.pump();
      final e = Devtools.network.begin(
        source: NetworkSource.io,
        method: 'GET',
        uri: Uri.parse('https://a.test/x'),
      )!;
      Devtools.network.complete(e, statusCode: 500);
      await tester.pump();
      await expand(tester);
      expect(find.byKey(const ValueKey<String>('devtools_error_dot_network')), findsNothing);
    });
  });

  group('panel', () {
    Future<void> openTool(WidgetTester tester, String id) async {
      await expand(tester);
      await tester.tap(find.byKey(itemKey(id)));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('backspace deletes in a devtools text field', (tester) async {
      // The kit sits above MaterialApp with its own Overlay and Navigator, so
      // it does not inherit the text-editing shortcuts and actions WidgetsApp
      // installs. Typing reaches the field through the IME either way;
      // Backspace is a key event and needs those bindings.
      await tester.pumpWidget(app());
      await tester.pump();
      await openTool(tester, 'logs');

      final search = find.byKey(const ValueKey<String>('devtools_logs_search'));
      expect(search, findsOneWidget);
      await tester.tap(search);
      await tester.pump();
      await tester.enterText(search, 'abc');
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();

      expect(
        tester
            .widget<EditableText>(find.descendant(of: search, matching: find.byType(EditableText)))
            .controller
            .text,
        'ab',
        reason: 'backspace must delete inside the devtools overlay too',
      );
    });

    testWidgets('Logs item opens the Logs screen and shows entries', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      Devtools.log('visible entry', tag: 'demo', level: LogLevel.warning);
      await openTool(tester, 'logs');
      expect(find.byKey(const ValueKey<String>('devtools_panel_close')), findsOneWidget);
      expect(find.text('visible entry'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('devtools_logs_console_switch')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_panel_close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey<String>('devtools_panel_close')), findsNothing);
      expect(find.byKey(mainKey), findsOneWidget);
    });

    testWidgets('console capture switch toggles hooks at runtime', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final original = debugPrint;
      await openTool(tester, 'logs');
      expect(Devtools.consoleCapture.value, isFalse);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_logs_console_switch')));
      await tester.pump();
      expect(Devtools.consoleCapture.value, isTrue);
      debugPrint('from console');
      await tester.pump();
      expect(Devtools.logger.length, 1);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_logs_console_switch')));
      await tester.pump();
      expect(Devtools.consoleCapture.value, isFalse);
      expect(identical(debugPrint, original), isTrue);
    });

    testWidgets('tool page has no tab bar, hides the floating button, back returns', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.pump();
      await openTool(tester, 'network');
      expect(find.byKey(const ValueKey<String>('devtools_tab_network')), findsNothing);
      expect(find.byKey(const ValueKey<String>('devtools_tab_logs')), findsNothing);
      expect(find.byType(TabBar), findsNothing);
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('Network'), findsOneWidget); // AppBar title
      expect(find.byKey(mainKey), findsNothing, reason: 'FAB hidden while a tool is open');

      await tester.tap(find.byKey(const ValueKey<String>('devtools_panel_close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AppBar), findsNothing);
      expect(find.byKey(mainKey), findsOneWidget);
      expect(find.text('hello app'), findsOneWidget);
    });

    testWidgets('Network item lists captured requests and opens detail', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      final e = Devtools.network.begin(
        source: NetworkSource.dio,
        method: 'POST',
        uri: Uri.parse('https://api.test/v1/items'),
        requestBody: '{"a":1}',
        requestHeaders: {'Authorization': 'Bearer x'},
      )!;
      Devtools.network.complete(e, statusCode: 201, body: '{"id":9}', size: 8);
      await openTool(tester, 'network');
      expect(find.text('POST  /v1/items'), findsOneWidget);
      expect(find.text('201'), findsOneWidget);

      await tester.tap(find.text('POST  /v1/items'));
      await tester.pumpAndSettle();
      expect(find.text('Overview'), findsOneWidget);
      expect(find.text('Copy as cURL'), findsWidgets);
      await tester.tap(find.text('Request'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Authorization: ***', findRichText: true), findsOneWidget);
    });

    testWidgets('DB with no source: clean page, hint inside SafeArea', (tester) async {
      for (final src in DbLens.registry.getSources()) {
        DbLens.unregisterSource(src.sourceId);
      }
      await tester.pumpWidget(app());
      await tester.pump();
      await openTool(tester, 'db');
      expect(find.byKey(const ValueKey<String>('devtools_db_hint')), findsOneWidget);
      expect(find.byType(DbLensPanel), findsNothing);
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('devtools_panel_close')), findsOneWidget);
    });

    testWidgets('DB with a source: lands in the db_lens browser, no hint, no sheet', (
      tester,
    ) async {
      DbLens.registerSource(_FakeSource());
      addTearDown(() => DbLens.unregisterSource('fake'));
      await tester.pumpWidget(app());
      await tester.pump();
      await openTool(tester, 'db');
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey<String>('devtools_db_hint')), findsNothing);
      expect(find.byType(DbLensPanel), findsNothing, reason: 'no bottom-sheet panel chrome');
      expect(
        find.byKey(const ValueKey<String>('devtools_panel_close')),
        findsNothing,
        reason: 'only the browser page is on screen',
      );
      expect(find.text('Fake DB'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('xray overlay', () {
    const mainDot = ValueKey<String>('devtools_main_active_dot');

    testWidgets('tap on the Xray item toggles badges, closes menu, shows indicator', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await tester.pump();
      expect(find.byKey(mainDot), findsNothing);

      await expand(tester);
      await tester.tap(find.byKey(itemKey('xray')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(Devtools.xray.showBadges, isTrue);
      expect(find.byKey(itemKey('xray')), findsNothing, reason: 'menu closed');
      expect(find.byType(AppBar), findsNothing, reason: 'no page opened');
      expect(find.byKey(mainDot), findsOneWidget, reason: 'main button shows Xray is on');
      expect(find.text('KEY has_key'), findsOneWidget);

      // Item is highlighted while on; other tools are unaffected.
      await expand(tester);
      expect(find.byKey(const ValueKey<String>('devtools_item_active_dot')), findsOneWidget);
      expect(Devtools.consoleCapture.value, isFalse);
      expect(Devtools.network.length, 0);

      await tester.tap(find.byKey(itemKey('xray')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(Devtools.xray.showBadges, isFalse);
      expect(find.byKey(mainDot), findsNothing);
      expect(find.text('KEY has_key'), findsNothing);
    });

    testWidgets('long-press on the Xray item opens the Xray page', (tester) async {
      await tester.pumpWidget(app());
      await tester.pump();
      await expand(tester);
      await tester.longPress(find.byKey(itemKey('xray')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text('Xray'), findsWidgets);
      expect(find.byKey(const ValueKey<String>('devtools_xray_badges_switch')), findsOneWidget);
      expect(Devtools.xray.showBadges, isFalse, reason: 'long-press does not toggle');
    });

    testWidgets('badges stay usable: tap badge, copy id', (tester) async {
      final copied = mockClipboard(tester);
      await tester.pumpWidget(app());
      await tester.pump();
      expect(Devtools.xray.showBadges, isFalse);

      await expand(tester);
      await tester.tap(find.byKey(itemKey('xray')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(Devtools.xray.showBadges, isTrue);
      expect(find.text('KEY has_key'), findsOneWidget);
      expect(find.textContaining('MISSING'), findsWidgets);

      // Tap a badge -> detail sheet with copy.
      await tester.tap(find.text('KEY has_key'));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('devtools_xray_sheet')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_copy')));
      await tester.pump(const Duration(milliseconds: 50));
      expect(Devtools.xray.lastCopied, 'has_key');
      expect(copied, <String>['has_key']);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('Xray screen lists widgets, filters and copies an id', (tester) async {
      final copied = mockClipboard(tester);
      await tester.pumpWidget(app());
      await tester.pump();
      await expand(tester);
      await tester.longPress(find.byKey(itemKey('xray')));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('has_key'), findsOneWidget);
      await tester.tap(find.text('Missing ID').last);
      await tester.pump();
      expect(find.text('has_key'), findsNothing);
      await tester.tap(find.text('All'));
      await tester.pump();
      await tester.tap(find.text('has_key'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(Devtools.xray.lastCopied, 'has_key');
      expect(copied, <String>['has_key']);
      await tester.pump(const Duration(seconds: 3));
    });
  });

  testWidgets('UI follows the configured locale (Indonesian)', (tester) async {
    await tester.pumpWidget(app(config: const DevtoolsConfig(locale: Locale('id'))));
    await tester.pump();
    await expand(tester);
    expect(find.byTooltip('Jaringan'), findsOneWidget);
    expect(find.byTooltip('Network'), findsNothing);
  });
}
