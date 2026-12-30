import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_devtools_kit/src/xray/cli/xray_cli.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _kit(Widget home) => FlutterDevtoolsKit(
  config: const DevtoolsConfig(),
  child: MaterialApp(home: home),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('tooltip bubble', () {
    testWidgets('is listed and maps back to the app Tooltip for injection', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: Center(
              child: Tooltip(
                message: 'Unique tip',
                child: TextButton(onPressed: () {}, child: const Text('Trigger')),
              ),
            ),
          ),
        ),
      );
      final g = await tester.startGesture(tester.getCenter(find.text('Trigger')));
      await tester.pump(const Duration(seconds: 2));
      Devtools.xray.rescan();
      final bubble = Devtools.xray.result.nodes.firstWhere((n) => n.widgetType == 'TooltipBubble');
      expect(bubble.label, 'Unique tip');
      expect(bubble.layer, XrayLayer.tooltip);
      expect(bubble.locateOnly, isFalse);
      expect(bubble.anchorType, 'Tooltip');
      expect(bubble.hasSource, isTrue);
      expect(bubble.sourceFile, endsWith('xray_workarounds_test.dart'));
      // The export points at the app's Tooltip(...) call.
      final pick = bubble.toPick();
      expect(pick.widgetType, 'Tooltip');
      expect(pick.hasLocation, isTrue);
      await g.up();
    });

    testWidgets('ambiguous message: locate-only, and it says so', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: Column(
              children: [
                Tooltip(
                  message: 'Same tip',
                  child: TextButton(onPressed: () {}, child: const Text('One')),
                ),
                Tooltip(
                  message: 'Same tip',
                  child: TextButton(onPressed: () {}, child: const Text('Two')),
                ),
              ],
            ),
          ),
        ),
      );
      final g = await tester.startGesture(tester.getCenter(find.text('One')));
      await tester.pump(const Duration(seconds: 2));
      Devtools.xray.rescan();
      final bubble = Devtools.xray.result.nodes.firstWhere((n) => n.widgetType == 'TooltipBubble');
      expect(bubble.locateOnly, isTrue);
      expect(bubble.injectable, isFalse);
      await g.up();
    });
  });

  group('legacy BottomNavigationBar', () {
    testWidgets('tiles anchor on the app Icon; the CLI wraps that Icon', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            bottomNavigationBar: BottomNavigationBar(
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Bottom home'),
                BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Bottom me'),
              ],
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final tile = Devtools.xray.result.nodes.firstWhere((n) => n.label == 'Bottom home');
      expect(tile.anchorType, 'Icon');
      expect(tile.hasSource, isTrue);
      final pick = tile.toPick();
      expect(pick.widgetType, 'Icon');
      expect(pick.line, isNotNull);

      // The CLI: same shape of source, same kind of pick.
      final dir = Directory.systemTemp.createTempSync('xray_bnb');
      addTearDown(() => dir.deleteSync(recursive: true));
      Directory('${dir.path}/lib').createSync();
      const src = '''
import 'package:flutter/material.dart';

class Nav extends StatelessWidget {
  const Nav({super.key});

  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
      ],
    );
  }
}
''';
      final file = File('${dir.path}/lib/nav.dart')..writeAsStringSync(src);
      final idx = src.indexOf('Icon(Icons.home)');
      final before = src.substring(0, idx);
      final doc = XraySelectionDocument.from([
        XrayPick(
          id: 'nav_home',
          widgetType: 'Icon',
          screen: 'nav',
          file: Uri.file(file.absolute.path).toString(),
          line: '\n'.allMatches(before).length + 1,
          column: idx - (before.lastIndexOf('\n') + 1) + 1,
        ),
      ], now: DateTime.utc(2026, 1, 1));
      final sel = File('${dir.path}/sel.json')..writeAsStringSync(doc.toJsonString());
      final code = await XrayCli.run(
        ['--selection', sel.path, '--path', '${dir.path}/lib'],
        out: StringBuffer(),
        err: StringBuffer(),
      );
      expect(code, 0);
      expect(
        file.readAsStringSync(),
        contains("icon: Semantics(identifier: 'nav_home', child: Icon(Icons.home))"),
      );
    });
  });

  testWidgets('date-picker cell: no id possible, shows its accessibility label', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _kit(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDatePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime(2030),
                initialDate: DateTime(2026, 5, 10),
              ),
              child: const Text('Open date'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open date'));
    await _settle(tester);
    Devtools.xray.rescan();
    await tester.pump();
    Devtools.xray.rescan();
    final cell = Devtools.xray.result.nodes.firstWhere(
      (n) => n.layer == XrayLayer.dialog && n.label == '10' && n.widgetType == 'GestureDetector',
    );
    expect(cell.frameworkInternal, isTrue);
    expect(cell.injectable, isFalse);
    expect(cell.a11yLabel, isNotNull);
    expect(cell.a11yLabel, contains('May'));
    expect(cell.usesA11yLocator, isTrue);
    expect(cell.badgePrefix, 'A11Y');
    handle.dispose();
  });

  group('occlusion by hit testing', () {
    testWidgets('an opaque Container over a button covers it: reported, no badge', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: Stack(
              children: [
                Align(
                  alignment: Alignment.topLeft,
                  child: TextButton(onPressed: () {}, child: const Text('Hidden btn')),
                ),
                Align(
                  alignment: Alignment.topRight,
                  child: TextButton(onPressed: () {}, child: const Text('Free btn')),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  width: 200,
                  height: 120,
                  child: Container(color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      );
      Devtools.xray.setShowBadges(true);
      await tester.pump();
      Devtools.xray.rescan();
      await tester.pump();
      XrayNode n(String l) => Devtools.xray.result.nodes.firstWhere((x) => x.label == l);
      expect(n('Hidden btn').covered, isTrue);
      expect(
        find.byKey(ValueKey<String>('devtools_xray_badge_${n('Hidden btn').uid}')),
        findsNothing,
      );
      expect(n('Free btn').covered, isFalse);
      expect(
        find.byKey(ValueKey<String>('devtools_xray_badge_${n('Free btn').uid}')),
        findsOneWidget,
      );
    });

    testWidgets('nothing on top: nothing is reported covered (HUD never counts)', (tester) async {
      await tester.pumpWidget(
        _kit(
          Scaffold(
            body: Center(
              child: TextButton(onPressed: () {}, child: const Text('Open')),
            ),
          ),
        ),
      );
      Devtools.xray.setShowBadges(true);
      await tester.pump();
      Devtools.xray.rescan();
      expect(Devtools.xray.result.nodes.where((n) => n.covered || n.partlyCovered), isEmpty);
    });
  });
}
