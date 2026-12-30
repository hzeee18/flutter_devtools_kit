import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_devtools_kit/src/xray/cli/xray_cli.dart';
import 'package:flutter_test/flutter_test.dart';

class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(onPressed: () {}, child: const Text('Save')),
        TextButton(onPressed: () {}, child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('second')))),
          child: const Text('Next'),
        ),
      ],
    ),
  );
}

Widget _app({XrayConfig xray = const XrayConfig()}) => FlutterDevtoolsKit(
  config: DevtoolsConfig(xray: xray),
  child: const MaterialApp(home: _Page()),
);

XrayNode _node(String label) =>
    Devtools.xray.result.nodes.firstWhere((n) => n.label == label && n.widgetType == 'TextButton');

Future<void> _openInventory(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('devtools_radial_main')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.longPress(find.byKey(const ValueKey<String>('devtools_radial_item_xray')));
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('XrayIdRules', () {
    test('valid snake_case ids', () {
      for (final id in ['login_button', 'a', 'a1', 'step_2_next', 'x_y_z']) {
        expect(XrayIdRules.validate(id), isNull, reason: id);
      }
    });

    test('each rule has its own problem', () {
      expect(XrayIdRules.validate(''), XrayIdProblem.empty);
      expect(XrayIdRules.validate('has space'), XrayIdProblem.whitespace);
      expect(XrayIdRules.validate('tab\tid'), XrayIdProblem.whitespace);
      expect(XrayIdRules.validate('1st_button'), XrayIdProblem.leadingDigit);
      expect(XrayIdRules.validate('LoginButton'), XrayIdProblem.uppercase);
      expect(XrayIdRules.validate('a-b'), XrayIdProblem.invalidChars);
      expect(XrayIdRules.validate('a.b'), XrayIdProblem.invalidChars);
      expect(XrayIdRules.validate('café'), XrayIdProblem.invalidChars);
      expect(XrayIdRules.validate('_a'), XrayIdProblem.underscores);
      expect(XrayIdRules.validate('a_'), XrayIdProblem.underscores);
      expect(XrayIdRules.validate('a__b'), XrayIdProblem.underscores);
      expect(XrayIdRules.validate('a' * 81), XrayIdProblem.tooLong);
    });

    test('a clash warns but stays valid', () {
      final c = XrayIdRules.check(' save_btn ', taken: const ['save_btn']);
      expect(c.isValid, isTrue);
      expect(c.clash, isTrue);
      expect(XrayIdRules.check('other', taken: const ['save_btn']).clash, isFalse);
      expect(XrayIdRules.check('Bad Id', taken: const ['Bad Id']).clash, isFalse);
    });
  });

  group('XrayNaming placeholders', () {
    test('known set and typo detection', () {
      expect(XrayNaming.placeholders, ['{screen}', '{file}', '{widget}', '{label}', '{index}']);
      expect(XrayNaming.unknownPlaceholders('{screen}_{widget}_{lable}_{x}'), ['{lable}', '{x}']);
      expect(XrayNaming.unknownPlaceholders(XrayNaming.defaultTemplate), isEmpty);
    });
  });

  group('custom ids', () {
    testWidgets('set, validate, survive a rescan, reset', (tester) async {
      await tester.pumpWidget(_app());
      Devtools.xray.rescan();
      final save = _node('Save');
      expect(save.canRename, isTrue);
      expect(save.suggestedId, 'page_text_button_save');

      // Invalid: refused, nothing changes.
      final bad = Devtools.xray.setCustomId(save, 'Not Valid');
      expect(bad.problem, XrayIdProblem.whitespace);
      expect(_node('Save').primaryId, 'page_text_button_save');

      expect(Devtools.xray.setCustomId(save, 'btn_save').isValid, isTrue);
      expect(_node('Save').primaryId, 'btn_save');
      expect(_node('Save').isCustom, isTrue);

      Devtools.xray.rescan(); // a rescan builds nodes from scratch
      expect(_node('Save').primaryId, 'btn_save');
      expect(_node('Cancel').primaryId, isNot('btn_save'));

      // Typing the suggestion again drops the override.
      Devtools.xray.setCustomId(_node('Save'), 'page_text_button_save');
      expect(_node('Save').isCustom, isFalse);

      Devtools.xray.setCustomId(_node('Save'), 'btn_save');
      Devtools.xray.resetCustomId(_node('Save'));
      expect(_node('Save').primaryId, 'page_text_button_save');
    });

    testWidgets('clash with another scan id or another selected id is reported', (tester) async {
      await tester.pumpWidget(_app());
      Devtools.xray.rescan();
      final c = Devtools.xray.checkCustomId(_node('Save'), 'page_text_button_cancel');
      expect(c.isValid, isTrue);
      expect(c.clash, isTrue);
      expect(Devtools.xray.checkCustomId(_node('Save'), 'fresh_id').clash, isFalse);
      // Its own current id is not a clash.
      expect(Devtools.xray.checkCustomId(_node('Save'), 'page_text_button_save').clash, isFalse);

      Devtools.xray.setCustomId(_node('Cancel'), 'picked_one');
      Devtools.xray.pick(_node('Cancel'));
      // The selection keeps the id even if the scan changes.
      expect(Devtools.xray.checkCustomId(_node('Save'), 'picked_one').clash, isTrue);
    });

    testWidgets('survives navigation and reaches the exported JSON verbatim', (tester) async {
      await tester.pumpWidget(_app());
      Devtools.xray.rescan();
      Devtools.xray.setCustomId(_node('Save'), 'my_custom_save');
      Devtools.xray.pick(_node('Save'));
      Devtools.xray.pick(_node('Cancel'));

      // Away and back.
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      Devtools.xray.rescan();
      expect(Devtools.xray.result.nodes.where((n) => n.label == 'Save'), isEmpty);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      Devtools.xray.rescan();
      expect(_node('Save').primaryId, 'my_custom_save');

      final doc = XraySelectionDocument.parse(Devtools.xray.exportSelection());
      expect(doc.entries.map((e) => e.id), ['my_custom_save', 'page_text_button_cancel']);
    });

    testWidgets('renaming an already picked widget updates the selection', (tester) async {
      await tester.pumpWidget(_app());
      Devtools.xray.rescan();
      Devtools.xray.pick(_node('Save'));
      Devtools.xray.setCustomId(_node('Save'), 'renamed_after_pick');
      expect(
        XraySelectionDocument.parse(Devtools.xray.exportSelection()).entries.single.id,
        'renamed_after_pick',
      );
      Devtools.xray.resetCustomId(_node('Save'));
      expect(
        XraySelectionDocument.parse(Devtools.xray.exportSelection()).entries.single.id,
        'page_text_button_save',
      );
    });

    testWidgets('widgets that already have an id cannot be renamed', (tester) async {
      await tester.pumpWidget(
        FlutterDevtoolsKit(
          config: const DevtoolsConfig(),
          child: MaterialApp(
            home: Scaffold(
              body: Semantics(
                identifier: 'real_id',
                child: TextButton(onPressed: () {}, child: const Text('Has id')),
              ),
            ),
          ),
        ),
      );
      Devtools.xray.rescan();
      final n = Devtools.xray.result.nodes.firstWhere((n) => n.label == 'Has id');
      expect(n.canRename, isFalse);
      Devtools.xray.setCustomId(n, 'something_else');
      expect(
        Devtools.xray.result.nodes.firstWhere((n) => n.label == 'Has id').primaryId,
        'real_id',
      );
    });
  });

  group('naming template', () {
    testWidgets('config template is the starting point; runtime change updates suggestions', (
      tester,
    ) async {
      await tester.pumpWidget(_app(xray: const XrayConfig(namingTemplate: '{widget}_{label}')));
      Devtools.xray.rescan();
      expect(Devtools.xray.namingTemplate, '{widget}_{label}');
      expect(_node('Save').suggestedId, 'text_button_save');

      Devtools.xray.setNamingTemplate('qa_{screen}_{label}');
      expect(Devtools.xray.hasRuntimeTemplate, isTrue);
      expect(_node('Save').suggestedId, 'qa_page_save');
      expect(_node('Cancel').suggestedId, 'qa_page_cancel');

      Devtools.xray.resetNamingTemplate();
      expect(Devtools.xray.namingTemplate, '{widget}_{label}');
      expect(_node('Save').suggestedId, 'text_button_save');
    });

    testWidgets('hand-typed ids are never overwritten by a template change', (tester) async {
      await tester.pumpWidget(_app());
      Devtools.xray.rescan();
      Devtools.xray.setCustomId(_node('Save'), 'keep_me');
      Devtools.xray.pick(_node('Save'));
      Devtools.xray.pick(_node('Cancel'));

      Devtools.xray.setNamingTemplate('{label}_{widget}');
      expect(_node('Save').primaryId, 'keep_me');
      expect(_node('Save').suggestedId, 'save_text_button'); // suggestion moved on
      expect(_node('Cancel').primaryId, 'cancel_text_button');

      // The selection follows: custom kept, non-custom re-suggested.
      final ids = XraySelectionDocument.parse(
        Devtools.xray.exportSelection(),
      ).entries.map((e) => e.id);
      expect(ids, ['keep_me', 'cancel_text_button']);

      Devtools.xray.setNamingTemplate('   '); // empty: back to the config default
      expect(Devtools.xray.hasRuntimeTemplate, isFalse);
      expect(_node('Cancel').primaryId, 'page_text_button_cancel');
    });

    testWidgets('Devtools.reset clears the runtime template and custom ids', (tester) async {
      await tester.pumpWidget(_app());
      Devtools.xray.rescan();
      Devtools.xray.setNamingTemplate('{label}');
      final save = _node('Save');
      Devtools.xray.setCustomId(save, 'gone_after_reset');
      expect(Devtools.xray.customIdOf(save), 'gone_after_reset');
      Devtools.reset();
      expect(Devtools.xray.hasRuntimeTemplate, isFalse);
      expect(Devtools.xray.customIdOf(save), isNull);
    });
  });

  group('Xray page UI', () {
    testWidgets('rename dialog validates as you type, saves, resets', (tester) async {
      await tester.pumpWidget(_app());
      await _openInventory(tester);
      Devtools.xray.rescan();
      final save = _node('Save');
      await tester.tap(find.byKey(ValueKey<String>('devtools_xray_rename_${save.uid}')));
      await tester.pumpAndSettle();

      final field = find.byKey(const ValueKey<String>('devtools_xray_rename_field'));
      expect(tester.widget<TextField>(field).controller!.text, 'page_text_button_save');

      String message() => tester
          .widget<Text>(find.byKey(const ValueKey<String>('devtools_xray_rename_message')))
          .data!;
      Finder saveButton() => find.byKey(const ValueKey<String>('devtools_xray_rename_save'));

      await tester.enterText(field, 'Bad id');
      await tester.pump();
      expect(message(), const DevtoolsStringsEn().xrayIdSpaces);
      expect(tester.widget<FilledButton>(saveButton()).onPressed, isNull);

      await tester.enterText(field, '9lives');
      await tester.pump();
      expect(message(), const DevtoolsStringsEn().xrayIdLeadingDigit);

      await tester.enterText(field, 'page_text_button_cancel');
      await tester.pump();
      expect(message(), const DevtoolsStringsEn().xrayIdClash);
      expect(tester.widget<FilledButton>(saveButton()).onPressed, isNotNull);

      await tester.enterText(field, 'save_btn');
      await tester.pump();
      expect(message(), const DevtoolsStringsEn().xrayIdValid);
      await tester.tap(saveButton());
      await tester.pumpAndSettle();
      expect(_node('Save').primaryId, 'save_btn');
      expect(find.text('save_btn'), findsOneWidget);
      expect(find.text(const DevtoolsStringsEn().xrayCustomBadge), findsOneWidget);

      // Reset to suggested.
      await tester.tap(find.byKey(ValueKey<String>('devtools_xray_rename_${_node('Save').uid}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_rename_reset')));
      await tester.pumpAndSettle();
      expect(_node('Save').primaryId, 'page_text_button_save');
    });

    testWidgets('tapping the suggested id opens the editor', (tester) async {
      await tester.pumpWidget(_app());
      await _openInventory(tester);
      Devtools.xray.rescan();
      await tester.pump();
      await tester.tap(find.byKey(ValueKey<String>('devtools_xray_id_${_node('Save').uid}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('devtools_xray_rename_dialog')), findsOneWidget);
    });

    testWidgets('naming dialog: live preview, unknown placeholder, apply, reset', (tester) async {
      await tester.pumpWidget(_app());
      await _openInventory(tester);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('devtools_xray_naming_value'))).data,
        XrayNaming.defaultTemplate,
      );
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_naming_edit')));
      await tester.pumpAndSettle();

      Finder field() => find.byKey(const ValueKey<String>('devtools_xray_naming_field'));
      String preview() => tester
          .widget<Text>(find.byKey(const ValueKey<String>('devtools_xray_naming_preview')))
          .data!;
      expect(preview(), startsWith('page_text_button_'));

      await tester.enterText(field(), 'x_{widget}_{lable}');
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('devtools_xray_naming_unknown')), findsOneWidget);

      await tester.enterText(field(), 'qa_{label}');
      await tester.pump();
      expect(preview(), startsWith('qa_'));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_naming_apply')));
      await tester.pumpAndSettle();
      expect(Devtools.xray.namingTemplate, 'qa_{label}');
      expect(_node('Save').suggestedId, 'qa_save');
      expect(
        tester.widget<Text>(find.byKey(const ValueKey<String>('devtools_xray_naming_value'))).data,
        'qa_{label}',
      );

      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_naming_edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_xray_naming_reset')));
      await tester.pumpAndSettle();
      expect(Devtools.xray.namingTemplate, XrayNaming.defaultTemplate);
      expect(_node('Save').suggestedId, 'page_text_button_save');
    });

    test('every new string exists in en and id and differs', () {
      const en = DevtoolsStringsEn();
      const id = DevtoolsStringsId();
      expect(en.xrayLocateBack, isNot(id.xrayLocateBack));
      expect(en.xrayRenameReset, isNot(id.xrayRenameReset));
      expect(en.xrayIdClash, isNot(id.xrayIdClash));
      expect(en.xrayNamingReset, isNot(id.xrayNamingReset));
      expect(en.xrayLocateGone, isNot(id.xrayLocateGone));
    });
  });

  group('CLI injects a custom id verbatim', () {
    test('selection with a hand-typed id', () async {
      final dir = Directory.systemTemp.createTempSync('xray_custom_id');
      addTearDown(() => dir.deleteSync(recursive: true));
      Directory('${dir.path}/lib').createSync();
      const src = '''
import 'package:flutter/material.dart';

class CartPage extends StatelessWidget {
  const CartPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(children: [ElevatedButton(onPressed: () {}, child: const Text('Pay'))]);
  }
}
''';
      final file = File('${dir.path}/lib/cart_page.dart')..writeAsStringSync(src);
      final idx = src.indexOf('ElevatedButton(');
      final before = src.substring(0, idx);
      final line = '\n'.allMatches(before).length + 1;
      final col = idx - (before.lastIndexOf('\n') + 1) + 1;
      final doc = XraySelectionDocument.from([
        XrayPick(
          id: 'my_pay_button_9',
          widgetType: 'ElevatedButton',
          screen: 'cart_page',
          label: 'Pay',
          file: Uri.file(file.absolute.path).toString(),
          line: line,
          column: col,
        ),
      ], now: DateTime.utc(2026, 1, 1));
      final sel = File('${dir.path}/sel.json')..writeAsStringSync(doc.toJsonString());
      final out = StringBuffer();
      final code = await XrayCli.run(
        ['--selection', sel.path, '--path', '${dir.path}/lib'],
        out: out,
        err: StringBuffer(),
      );
      expect(code, 0);
      expect(file.readAsStringSync(), contains("identifier: 'my_pay_button_9'"));
      expect(out.toString(), contains('my_pay_button_9'));
    });

    test('--template uses the same placeholder set as the runtime', () async {
      expect(
        XrayNaming.buildId(
          screen: 'cart_page',
          widgetType: 'ElevatedButton',
          label: 'Pay',
          index: 2,
          template: '{file}-{widget}-{index}-{label}',
        ),
        'cart_page_elevated_button_2_pay',
      );
    });
  });
}
