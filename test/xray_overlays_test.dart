import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

final List<String> _taps = <String>[];

class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Home'),
      actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.search), tooltip: 'Search')],
    ),
    drawer: Drawer(
      child: ListView(
        children: [
          ListTile(title: const Text('Drawer item'), onTap: () {}),
          ListTile(title: const Text('Another item'), onTap: () {}),
        ],
      ),
    ),
    body: Builder(
      builder: (context) => Column(
        children: [
          TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('Confirm'),
                content: const TextField(decoration: InputDecoration(labelText: 'Reason')),
                actions: [
                  TextButton(onPressed: () {}, child: const Text('Cancel')),
                  TextButton(onPressed: () => _taps.add('send'), child: const Text('Send')),
                ],
              ),
            ),
            child: const Text('Open dialog'),
          ),
          TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => SizedBox(
                height: 200,
                child: Column(
                  children: [
                    ListTile(title: const Text('Sheet option'), onTap: () {}),
                    FilledButton(onPressed: () {}, child: const Text('Sheet confirm')),
                  ],
                ),
              ),
            ),
            child: const Text('Open sheet'),
          ),
          PopupMenuButton<int>(
            itemBuilder: (_) => const [
              PopupMenuItem<int>(value: 1, child: Text('Menu one')),
              PopupMenuItem<int>(value: 2, child: Text('Menu two')),
            ],
            child: const Padding(padding: EdgeInsets.all(12), child: Text('Open menu')),
          ),
          TextButton(
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Saved'),
                duration: const Duration(minutes: 5),
                action: SnackBarAction(label: 'Undo', onPressed: () {}),
              ),
            ),
            child: const Text('Open snackbar'),
          ),
          TextButton(
            onPressed: () => Scaffold.of(context).openDrawer(),
            child: const Text('Open drawer'),
          ),
        ],
      ),
    ),
  );
}

Widget _app() => const FlutterDevtoolsKit(
  config: DevtoolsConfig(),
  child: MaterialApp(home: _Home()),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Finder _badge(XrayNode n) => find.byKey(ValueKey<String>('devtools_xray_badge_${n.uid}'));

XrayNode _node(String label, {String? type}) => Devtools.xray.result.nodes.firstWhere(
  (n) => n.label == label && (type == null || n.widgetType == type),
);

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('dialog', () {
    testWidgets('inventory scopes to the dialog; the page behind is covered', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('Open dialog'));
      await _settle(tester);
      Devtools.xray.rescan();
      final r = Devtools.xray.result;

      final field = _node('Reason', type: 'TextField');
      final cancel = _node('Cancel');
      final send = _node('Send');
      for (final n in [field, cancel, send]) {
        expect(n.layer, XrayLayer.dialog);
        expect(n.covered, isFalse);
        expect(n.onScreen, isTrue);
      }
      // Not "display_feature_sub_screen": the surface names the screen.
      expect(send.screenName, 'dialog');
      expect(send.suggestedId, 'dialog_text_button_send');
      final behind = r.nodes.where((n) => n.layer == XrayLayer.page);
      expect(behind, isNotEmpty);
      expect(behind.every((n) => n.covered), isTrue);

      // Inventory order: dialog first, covered page last.
      final list = Devtools.xray.visibleNodes;
      expect(list.first.layer, XrayLayer.dialog);
      expect(list.last.covered, isTrue);
    });

    testWidgets('the kit HUD never shows up in the scan', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('Open dialog'));
      await _settle(tester);
      Devtools.xray.rescan();
      for (final n in Devtools.xray.result.nodes) {
        var inHud = false;
        n.element!.target!.visitAncestorElements((e) {
          if (e.widget.runtimeType.toString() == 'DevtoolsHud') inHud = true;
          return !inHud;
        });
        expect(inHud, isFalse, reason: n.primaryId);
      }
    });

    testWidgets('badges paint on the dialog widgets and never on covered page widgets', (
      tester,
    ) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('Open dialog'));
      await _settle(tester);
      Devtools.xray.setShowBadges(true);
      await tester.pump();
      final send = _node('Send');
      expect(_badge(send), findsOneWidget);
      // The badge sits on the button's top-left corner, above the dialog.
      final badgeTopLeft = tester.getTopLeft(_badge(send));
      expect(badgeTopLeft.dx, closeTo(send.bounds.left, 1));
      expect(badgeTopLeft.dy, closeTo(send.bounds.top, 1));
      for (final n in Devtools.xray.result.nodes.where((n) => n.covered)) {
        expect(_badge(n), findsNothing);
      }
    });

    testWidgets('with badges off, dialog buttons are tappable through the kit', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('Open dialog'));
      await _settle(tester);
      _taps.clear();
      await tester.tap(find.text('Send'));
      await tester.pump();
      expect(_taps, ['send']);
    });

    testWidgets('locate highlights a widget inside the dialog, above it', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('Open dialog'));
      await _settle(tester);
      Devtools.xray.rescan();
      final field = _node('Reason', type: 'TextField');
      await Devtools.xray.locate(field);
      await tester.pump();
      final st = Devtools.xray.locating!;
      expect(st.status, XrayLocateStatus.found);
      expect(st.bounds, isNotNull);
      final actual = tester.getRect(find.byType(TextField));
      expect(st.bounds!.left, closeTo(actual.left, 1));
      expect(st.bounds!.top, closeTo(actual.top, 1));
      expect(st.bounds!.width, closeTo(actual.width, 1));
      expect(find.byKey(const ValueKey<String>('devtools_xray_locate')), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      Devtools.xray.clearLocate();
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('devtools_xray_locate')), findsNothing);
    });

    testWidgets('locating a covered page widget says it is behind the dialog', (tester) async {
      await tester.pumpWidget(_app());
      Devtools.xray.rescan();
      final open = _node('Open sheet');
      await tester.tap(find.text('Open dialog'));
      await _settle(tester);
      final st = await Devtools.xray.locate(open);
      expect(st.status, XrayLocateStatus.covered);
      expect(st.bounds, isNull);
    });

    testWidgets('selecting dialog widgets exports them with their id', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(find.text('Open dialog'));
      await _settle(tester);
      Devtools.xray.rescan();
      Devtools.xray
        ..pick(_node('Send'))
        ..pick(_node('Reason', type: 'TextField'));
      final doc = XraySelectionDocument.parse(Devtools.xray.exportSelection());
      expect(doc.entries.map((e) => e.id), ['dialog_text_button_send', 'dialog_text_field_reason']);
      expect(doc.entries.every((e) => e.screen == 'dialog'), isTrue);
    });
  });

  testWidgets('modal bottom sheet: listed, badged, locatable, selectable', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Open sheet'));
    await _settle(tester);
    Devtools.xray.setShowBadges(true);
    await tester.pump();
    final confirm = _node('Sheet confirm');
    final option = _node('Sheet option');
    expect(confirm.layer, XrayLayer.bottomSheet);
    expect(option.layer, XrayLayer.bottomSheet);
    expect(confirm.screenName, 'bottom_sheet');
    expect(_badge(confirm), findsOneWidget);
    expect(_node('Open dialog').covered, isTrue);
    final st = await Devtools.xray.locate(confirm);
    expect(st.status, XrayLocateStatus.found);
    Devtools.xray.pick(confirm);
    expect(XraySelectionDocument.parse(Devtools.xray.exportSelection()).entries, hasLength(1));
  });

  testWidgets('popup menu items are listed on the menu surface', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Open menu'));
    await _settle(tester);
    Devtools.xray.setShowBadges(true);
    await tester.pump();
    final one = _node('Menu one');
    final two = _node('Menu two');
    expect(one.widgetType, 'PopupMenuItem');
    expect(one.layer, XrayLayer.menu);
    expect(one.covered, isFalse);
    expect(_badge(one), findsOneWidget);
    expect(_badge(two), findsOneWidget);
    // The framework InkWell inside the item is not a second row.
    expect(Devtools.xray.result.nodes.where((n) => n.layer == XrayLayer.menu), hasLength(2));
    expect((await Devtools.xray.locate(two)).status, XrayLocateStatus.found);
    Devtools.xray.pick(two);
    expect(Devtools.xray.exportSelection(), contains('menu_popup_menu_item_menu_two'));
  });

  testWidgets('snackbar action is listed and is not covered', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Open snackbar'));
    await _settle(tester);
    Devtools.xray.setShowBadges(true);
    await tester.pump();
    final undo = _node('Undo');
    expect(undo.widgetType, 'SnackBarAction');
    expect(undo.layer, XrayLayer.snackbar);
    expect(undo.covered, isFalse);
    // The page keeps working behind a snackbar.
    expect(_node('Open dialog').covered, isFalse);
    expect(_badge(undo), findsOneWidget);
    expect((await Devtools.xray.locate(undo)).status, XrayLocateStatus.found);
    Devtools.xray.pick(undo);
    expect(
      XraySelectionDocument.parse(Devtools.xray.exportSelection()).entries.single.label,
      'Undo',
    );
  });

  testWidgets('drawer contents are listed; the page behind is covered', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Open drawer'));
    await _settle(tester);
    Devtools.xray.setShowBadges(true);
    await tester.pump();
    final item = _node('Drawer item');
    expect(item.layer, XrayLayer.drawer);
    expect(item.covered, isFalse);
    expect(_badge(item), findsOneWidget);
    expect(_node('Open dialog').covered, isTrue);
    expect((await Devtools.xray.locate(item)).status, XrayLocateStatus.found);
    Devtools.xray.pick(item);
    expect(XraySelectionDocument.parse(Devtools.xray.exportSelection()).entries, hasLength(1));
  });

  testWidgets('closed drawer: no edge-swipe detector in the inventory', (tester) async {
    await tester.pumpWidget(_app());
    Devtools.xray.rescan();
    expect(Devtools.xray.result.nodes.where((n) => n.layer == XrayLayer.drawer), isEmpty);
    expect(_node('Open dialog').covered, isFalse);
  });
}
