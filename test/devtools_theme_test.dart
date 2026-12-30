import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_devtools_kit/src/core/ui/ui.dart';
import 'package:flutter_devtools_kit/src/db/db_lens_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const Key _mainKey = ValueKey<String>('devtools_radial_main');

const DevtoolsTheme _custom = DevtoolsTheme(
  background: Color(0xFF101820),
  surface: Color(0xFF1B2733),
  accent: Color(0xFFFF8800),
);

Widget _app({DevtoolsConfig config = const DevtoolsConfig()}) => FlutterDevtoolsKit(
  config: config,
  child: const MaterialApp(home: Scaffold(body: Text('host'))),
);

Future<void> _openTool(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(_mainKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  final item = find.byKey(ValueKey<String>('devtools_radial_item_$id'));
  // Xray: tap toggles the badges, long-press opens its page.
  id == 'xray' ? await tester.longPress(item) : await tester.tap(item);
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  rowSplashTests();
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('DevtoolsTheme tokens', () {
    test('default is the dark debugger palette with monospace code font', () {
      const t = DevtoolsTheme();
      expect(t.background.computeLuminance(), lessThan(0.02));
      expect(t.fontFamily, 'monospace');
      expect(t.uiFontFamily, isNull);
      expect(t.code.fontFamily, 'monospace');
      expect(t.body.fontFamily, isNull);
    });

    test('text tokens meet contrast on background and surfaces', () {
      for (final t in <DevtoolsTheme>[const DevtoolsTheme(), DevtoolsTheme.light()]) {
        for (final bg in <Color>[t.background, t.surface, t.surfaceVariant]) {
          expect(_contrast(t.textPrimary, bg), greaterThan(7));
          expect(_contrast(t.textSecondary, bg), greaterThan(4.5));
          expect(_contrast(t.textMuted, bg), greaterThan(4.5));
        }
        for (final c in <Color>[t.success, t.warning, t.error, t.info, t.special]) {
          expect(_contrast(c, t.background), greaterThan(4.5));
          expect(_contrast(t.onSolid, c), greaterThan(4.5));
        }
        expect(_contrast(t.onAccent, t.accent), greaterThan(4.5));
      }
    });

    test('status, method and level colors come from the tokens', () {
      const t = DevtoolsTheme();
      expect(t.statusColor(200), t.success);
      expect(t.statusColor(302), t.info);
      expect(t.statusColor(404), t.warning);
      expect(t.statusColor(503), t.error);
      expect(t.statusColor(200, failed: true), t.error);
      expect(t.statusColor(null), t.textMuted);
      expect(t.methodColor('get'), t.info);
      expect(t.methodColor('DELETE'), t.error);
      expect(t.levelColor(LogLevel.verbose), t.textMuted);
      expect(t.levelColor(LogLevel.error), t.error);
    });

    test('fromMaterialTheme follows the host color scheme', () {
      final host = ThemeData(colorSchemeSeed: Colors.teal, brightness: Brightness.dark);
      final t = DevtoolsTheme.fromMaterialTheme(host);
      expect(t.accent, host.colorScheme.primary);
      expect(t.surface, host.colorScheme.surface);
      expect(t.textPrimary, host.colorScheme.onSurface);
      expect(t.error, host.colorScheme.error);
      expect(t.fontFamily, 'monospace');
    });

    test('copyWith overrides only the given fields', () {
      final t = const DevtoolsTheme().copyWith(accent: Colors.pink, fontFamily: 'Menlo');
      expect(t.accent, Colors.pink);
      expect(t.fontFamily, 'Menlo');
      expect(t.background, const DevtoolsTheme().background);
    });
  });

  group('DevtoolsTheme.of resolution', () {
    testWidgets('falls back to the dark default with no scope and no config', (tester) async {
      late DevtoolsTheme resolved;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            resolved = DevtoolsTheme.of(context);
            expect(DevtoolsTheme.maybeOf(context), isNull);
            return const SizedBox();
          },
        ),
      );
      expect(identical(resolved, DevtoolsTheme.dark), isTrue);
    });

    testWidgets('falls back to config.theme when there is no scope', (tester) async {
      Devtools.init(const DevtoolsConfig(theme: _custom));
      late DevtoolsTheme resolved;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            resolved = DevtoolsTheme.of(context);
            return const SizedBox();
          },
        ),
      );
      expect(identical(resolved, _custom), isTrue);
    });

    testWidgets('nearest scope wins over config', (tester) async {
      Devtools.init(const DevtoolsConfig(theme: _custom));
      final scoped = DevtoolsTheme.light();
      late DevtoolsTheme resolved;
      await tester.pumpWidget(
        DevtoolsThemeScope(
          theme: scoped,
          child: Builder(
            builder: (context) {
              resolved = DevtoolsTheme.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(identical(resolved, scoped), isTrue);
    });
  });

  group('tools use the theme', () {
    testWidgets('default: tool page uses the dark background and shared app bar', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();
      await _openTool(tester, 'network');
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
      expect(scaffold.backgroundColor, const DevtoolsTheme().background);
      expect(find.byType(DevtoolsAppBar), findsOneWidget);
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.backgroundColor, const DevtoolsTheme().surface);
      expect(bar.toolbarHeight, DevtoolsAppBar.height);
      final title = tester.widget<Text>(find.text('Network'));
      expect(
        DefaultTextStyle.of(tester.element(find.text('Network'))).style.color,
        const DevtoolsTheme().textPrimary,
      );
      expect(title.data, 'Network');
    });

    testWidgets('config.theme override wins in every tool and nested route', (tester) async {
      await tester.pumpWidget(_app(config: const DevtoolsConfig(theme: _custom)));
      await tester.pump();
      for (final id in <String>['network', 'logs', 'xray']) {
        await _openTool(tester, id);
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
        expect(scaffold.backgroundColor, _custom.background, reason: id);
        expect(
          tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
          _custom.surface,
          reason: id,
        );
        final ctx = tester.element(find.byType(DevtoolsScaffold).last);
        expect(identical(DevtoolsTheme.of(ctx), _custom), isTrue, reason: id);
        await tester.tap(find.byKey(const ValueKey<String>('devtools_panel_close')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }
    });

    testWidgets('pushed detail route inherits the scope', (tester) async {
      await tester.pumpWidget(_app(config: const DevtoolsConfig(theme: _custom)));
      await tester.pump();
      Devtools.log('hello', level: LogLevel.error);
      await _openTool(tester, 'logs');
      final ctx = tester.element(find.byType(DevtoolsScaffold).last);
      final navigator = Navigator.of(ctx);
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const DevtoolsScaffold(body: SizedBox(key: ValueKey<String>('pushed'))),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final pushed = tester.element(find.byKey(const ValueKey<String>('pushed')));
      expect(identical(DevtoolsTheme.of(pushed), _custom), isTrue);
      expect(DevtoolsTheme.maybeOf(pushed), isNotNull);
    });

    testWidgets('log message text is monospace and themed', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();
      Devtools.log('themed message');
      await _openTool(tester, 'logs');
      final text = tester.widget<Text>(find.text('themed message'));
      expect(text.style?.fontFamily, 'monospace');
      expect(text.style?.color, const DevtoolsTheme().textPrimary);
    });

    testWidgets('font split: code is monospace, labels use the UI font', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pump();
      Devtools.log('code-ish message');
      await _openTool(tester, 'logs');
      final title = DefaultTextStyle.of(tester.element(find.text('Logs').first)).style;
      expect(title.fontFamily, isNot('monospace'));
      expect(tester.widget<Text>(find.text('code-ish message')).style?.fontFamily, 'monospace');
      final stamp = find.textContaining(RegExp(r'^\d\d:\d\d:\d\d'));
      expect(tester.widget<Text>(stamp.first).style?.fontFamily, isNot('monospace'));
    });
  });

  group('DbLensBridge', () {
    test('themeFor maps the dark tokens, not db_lens defaults', () {
      const t = DevtoolsTheme();
      final d = DbLensBridge.themeFor(t);
      expect(d.bg, t.background);
      expect(d.surface, t.surface);
      expect(d.textPrimary, t.textPrimary);
      expect(d.primary, t.accent);
      expect(d.onPrimary, t.onAccent);
      expect(d.danger, t.error);
      expect(d.headerBg, t.surfaceVariant);
      expect(d.editorBg, t.background);
      expect(d.primary, isNot(DbLensThemeData.browserDefaults.accent));
      expect(d.bg, isNot(DbLensThemeData.browserDefaults.bg));
      expect(_contrast(d.textPrimary, d.bg), greaterThan(7));
      expect(_contrast(d.onPrimary, d.primary), greaterThan(4.5));
      expect(_contrast(d.onSnackbar, d.snackbarBg), greaterThan(7));
    });

    test('light theme gives a light, readable palette', () {
      final t = DevtoolsTheme.light();
      final d = DbLensBridge.themeFor(t);
      expect(d.bg, t.background);
      expect(d.bg.computeLuminance(), greaterThan(0.8));
      expect(_contrast(d.textPrimary, d.bg), greaterThan(7));
      expect(_contrast(d.editorFg, d.editorBg), greaterThan(7));
      expect(_contrast(d.onPrimary, d.primary), greaterThan(4.5));
    });

    test('config carries the theme and leaves language alone', () {
      final c = DbLensBridge.config(_custom);
      expect(c.theme, isNotNull);
      expect(c.theme!.primary, _custom.accent);
      expect(c.locale, isNull);
      expect(c.strings, isNull);
    });
  });
}

void rowSplashTests() {
  testWidgets('DevtoolsListRow: flat feedback, no ripple/sparkle, taps still fire', (tester) async {
    var taps = 0, longs = 0;
    final theme = DevtoolsTheme.resolveDefault();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme.toMaterialTheme(),
        home: DevtoolsThemeScope(
          theme: theme,
          child: Scaffold(
            body: DevtoolsListRow(
              onTap: () => taps++,
              onLongPress: () => longs++,
              child: const SizedBox(height: 300, child: Text('row')),
            ),
          ),
        ),
      ),
    );
    final ctx = tester.element(find.byType(DevtoolsListRow));
    expect(Theme.of(ctx).splashFactory, same(NoSplash.splashFactory));
    expect(
      tester.widget<InkWell>(find.byType(InkWell)).splashFactory,
      same(NoSplash.splashFactory),
    );
    await tester.tap(find.text('row'));
    await tester.longPress(find.text('row'));
    await tester.pump();
    expect(taps, 1);
    expect(longs, 1);
  });
}
