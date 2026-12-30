import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const Text('Order total: 42'),
          Text('Payment failed'),
          ElevatedButton(onPressed: () {}, child: const Text('Pay')),
        ],
      ),
    );
  }
}

const _mainKey = ValueKey<String>('devtools_radial_main');

XrayScanResult scanAll(WidgetTester tester, {bool all = true}) => const XrayScanner().scan(
  tester.element(find.byType(CartPage)),
  viewport: const Size(800, 600),
  includeAllWidgets: all,
);

Future<void> openInventory(WidgetTester tester) async {
  await tester.tap(find.byKey(_mainKey));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.longPress(find.byKey(const ValueKey<String>('devtools_radial_item_xray')));
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('scanner: all widgets', () {
    testWidgets('default view lists the button only; all-widgets adds Text', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: CartPage()));
      final base = scanAll(tester, all: false);
      expect(base.nodes.map((n) => n.widgetType), <String>['ElevatedButton']);

      final all = scanAll(tester);
      final texts = all.nodes.where((n) => n.widgetType == 'Text').toList();
      expect(texts.map((n) => n.label), <String?>['Order total: 42', 'Payment failed']);
      // The button's own label Text and framework internals stay out.
      expect(all.nodes.where((n) => n.widgetType == 'RichText'), isEmpty);
      expect(all.nodes.where((n) => n.widgetType == 'Text' && n.label == 'Pay'), isEmpty);
      expect(texts.first.suggestedId, 'cart_page_text_order_total_42');
    });

    testWidgets('source location comes from the widget creation location', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: CartPage()));
      final nodes = scanAll(tester).nodes;
      final text = nodes.firstWhere((n) => n.label == 'Payment failed');
      // flutter test runs with --track-widget-creation. If a runner disables
      // it the locator reports "unavailable" instead of a wrong place.
      if (!XraySourceLocator.isAvailable) {
        expect(text.hasSource, isFalse);
        return;
      }
      expect(text.hasSource, isTrue);
      expect(text.sourceFile, endsWith('test/xray_selection_test.dart'));
      final lines = File(text.sourceFile!.replaceFirst('file://', '')).readAsLinesSync();
      final line = lines[text.sourceLine! - 1];
      expect(line.substring(text.sourceColumn! - 1), startsWith("Text('Payment failed')"));
      // Framework-created widgets have no (local) location.
      expect(XraySourceLocator.of(tester.element(find.byType(Overlay))), isNull);
    });
  });

  group('controller: selection state', () {
    testWidgets('add / remove / toggle / clear / count', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: CartPage()));
      final nodes = scanAll(tester).nodes;
      final a = nodes.firstWhere((n) => n.label == 'Order total: 42');
      final b = nodes.firstWhere((n) => n.label == 'Payment failed');
      final c = XrayController();
      addTearDown(c.dispose);
      var notified = 0;
      c.addListener(() => notified++);

      expect(c.pickCount, 0);
      c.pick(a);
      c.pick(b);
      expect(c.pickCount, 2);
      expect(c.isPicked(a), isTrue);
      expect(c.picks.map((p) => p.label), <String?>['Order total: 42', 'Payment failed']);

      c.pick(a); // picking twice is one entry
      expect(c.pickCount, 2);

      c.unpick(a);
      expect(c.pickCount, 1);
      expect(c.isPicked(a), isFalse);

      c.togglePick(a);
      expect(c.isPicked(a), isTrue);
      c.togglePick(a);
      expect(c.isPicked(a), isFalse);

      final before = notified;
      c.unpick(a); // nothing to remove: no notification
      expect(notified, before);

      c.clearPicks();
      expect(c.pickCount, 0);
      c.clearPicks(); // already empty
      expect(c.picks, isEmpty);
    });

    testWidgets('a pick survives a rescan (same widget, new scan)', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: CartPage()));
      final c = XrayController();
      addTearDown(c.dispose);
      c.pick(scanAll(tester).nodes.firstWhere((n) => n.label == 'Payment failed'));
      await tester.pump();
      final again = scanAll(tester).nodes.firstWhere((n) => n.label == 'Payment failed');
      expect(c.isPicked(again), isTrue);
    });

    test('show all widgets toggles and resets', () {
      final c = XrayController();
      addTearDown(c.dispose);
      expect(c.showAllWidgets, isFalse);
      c.setShowAllWidgets(true);
      expect(c.showAllWidgets, isTrue);
      c.reset();
      expect(c.showAllWidgets, isFalse);
      expect(c.pickCount, 0);
    });
  });

  group('export', () {
    testWidgets('JSON shape: version, generatedAt, entries[...]', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: CartPage()));
      final nodes = scanAll(tester).nodes;
      final c = XrayController()..pick(nodes.firstWhere((n) => n.label == 'Payment failed'));
      addTearDown(c.dispose);
      final json =
          jsonDecode(c.exportSelection(now: DateTime.utc(2026, 5, 6, 7))) as Map<String, Object?>;
      expect(json['version'], 1);
      expect(json['generatedAt'], '2026-05-06T07:00:00.000Z');
      final entries = json['entries']! as List<Object?>;
      expect(entries, hasLength(1));
      final e = entries.single! as Map<String, Object?>;
      expect(
        e.keys,
        containsAll(<String>[
          'id',
          'widgetType',
          'label',
          'screen',
          'file',
          'line',
          'column',
          'matchStrategy',
        ]),
      );
      expect(e['id'], 'cart_page_text_payment_failed');
      expect(e['widgetType'], 'Text');
      expect(e['label'], 'Payment failed');
      expect(e['screen'], 'cart_page');
      if (XraySourceLocator.isAvailable) {
        expect(e['matchStrategy'], 'location');
        expect(e['line'], isA<int>());
        expect(e['file'], endsWith('xray_selection_test.dart'));
      } else {
        expect(e['matchStrategy'], 'screen+type+label');
        expect(e['file'], isNull);
      }
    });

    test('without a location the strategy is screen+type+label', () {
      const p = XrayPick(id: 'a', widgetType: 'Text', screen: 's', label: 'x');
      expect(p.toJson()['matchStrategy'], 'screen+type+label');
      expect(p.hasLocation, isFalse);
      const q = XrayPick(
        id: 'a',
        widgetType: 'Text',
        screen: 's',
        file: 'f.dart',
        line: 1,
        column: 2,
      );
      expect(q.toJson()['matchStrategy'], 'location');
    });

    test('duplicates collapse and clashing ids get a suffix; round trips', () {
      const a = XrayPick(id: 'x', widgetType: 'Text', screen: 's', file: 'f', line: 1, column: 1);
      const b = XrayPick(id: 'x', widgetType: 'Text', screen: 's', file: 'f', line: 9, column: 1);
      final doc = XraySelectionDocument.from([a, a, b], now: DateTime.utc(2026));
      expect(doc.entries.map((e) => e.id), <String>['x', 'x_2']);
      final back = XraySelectionDocument.parse(doc.toJsonString());
      expect(back.entries.map((e) => e.id), <String>['x', 'x_2']);
      expect(back.entries.first.line, 1);
      expect(() => XraySelectionDocument.parse('{"version":1}'), throwsFormatException);
      expect(() => XraySelectionDocument.parse('[]'), throwsFormatException);
    });
  });

  group('UI', () {
    final copied = <String>[];
    final shared = <String>[];
    late Directory dir;

    setUp(() {
      copied.clear();
      shared.clear();
      dir = Directory.systemTemp.createTempSync('xray_sel_ui');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      dir.deleteSync(recursive: true);
    });

    Widget app() => FlutterDevtoolsKit(
      config: DevtoolsConfig(
        logs: LogsConfig(logDirectory: dir),
        onShare: (text, {subject}) async => shared.add(text),
      ),
      child: const MaterialApp(home: CartPage()),
    );

    testWidgets('inventory: show all, check rows, count, export, clear', (tester) async {
      await tester.pumpWidget(app());
      await openInventory(tester);

      // Default view: no Text rows.
      expect(find.text('cart_page_text_payment_failed'), findsNothing);
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_all_widgets_switch')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('cart_page_text_payment_failed'), findsOneWidget);

      expect(find.byKey(const ValueKey<String>('devtools_xray_pick_count')), findsNothing);
      final checkbox = find.byWidgetPredicate(
        (w) =>
            w is Checkbox &&
            (w.key as ValueKey<String>?)?.value.startsWith('devtools_xray_pick_') == true,
      );
      expect(checkbox, findsWidgets);
      final first = checkbox.first;
      await tester.tap(first);
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget); // the page's selection bar
      expect(Devtools.xray.pickCount, 1);

      // Copy.
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_export_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy selection JSON'));
      await tester.pumpAndSettle();
      expect(jsonDecode(copied.single)['entries'], hasLength(1));
      expect(find.text('Selection copied'), findsOneWidget);

      // Share via DevtoolsConfig.onShare.
      await tester.pump(const Duration(seconds: 5));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_export_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share selection'));
      await tester.pumpAndSettle();
      expect(shared, hasLength(1));
      expect(jsonDecode(shared.single)['version'], 1);

      // Save: file next to the logs, path shown.
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_export_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save selection to file'));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      final saved = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.uri.pathSegments.last.startsWith('xray_selection_'))
          .single;
      expect(saved.path, endsWith('.json'));
      expect(jsonDecode(saved.readAsStringSync())['entries'], hasLength(1));
      expect(find.textContaining('Selection saved: ${saved.path}'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_pick_clear')));
      await tester.pump();
      expect(Devtools.xray.pickCount, 0);
      expect(find.byKey(const ValueKey<String>('devtools_xray_pick_count')), findsNothing);
    });

    testWidgets('badge flow: sheet offers Select for generation, chip shows count', (tester) async {
      await tester.pumpWidget(app());
      Devtools.xray.setShowAllWidgets(true);
      Devtools.xray.setShowBadges(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));

      // Tapping a badge selects it (same as `controller.select`).
      Devtools.xray.select(
        Devtools.xray.result.nodes.firstWhere((n) => n.label == 'Payment failed'),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('devtools_xray_sheet')), findsOneWidget);
      expect(find.text('Select for generation'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_pick')));
      await tester.pump();
      expect(Devtools.xray.pickCount, 1);
      expect(find.byTooltip('1 selected'), findsWidgets);
      expect(find.byKey(const ValueKey<String>('devtools_xray_pick_chip')), findsOneWidget);
      expect(find.textContaining('Unselect'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_pick')));
      await tester.pump();
      expect(Devtools.xray.pickCount, 0);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_pick')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_pick_chip_clear')));
      await tester.pump();
      expect(Devtools.xray.pickCount, 0);
      Devtools.xray.setShowBadges(false);
      await tester.pump();
    });

    testWidgets('Indonesian strings', (tester) async {
      await tester.pumpWidget(
        FlutterDevtoolsKit(
          config: DevtoolsConfig(
            locale: const Locale('id'),
            logs: LogsConfig(logDirectory: dir),
          ),
          child: const MaterialApp(home: CartPage()),
        ),
      );
      await openInventory(tester);
      expect(find.text('Tampilkan semua widget'), findsOneWidget);
      Devtools.xray.setShowAllWidgets(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      Devtools.xray.pick(Devtools.xray.result.nodes.first);
      await tester.pump();
      expect(find.text('1 dipilih'), findsOneWidget);
      expect(find.text('Hapus pilihan'), findsOneWidget);
    });
  });
}
