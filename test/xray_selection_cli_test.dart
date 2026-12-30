import 'dart:io';

import 'package:flutter_devtools_kit/src/xray/cli/xray_cli.dart';
import 'package:flutter_devtools_kit/src/xray/cli/xray_selection_matcher.dart';
import 'package:flutter_devtools_kit/src/xray/core/xray_selection.dart';
import 'package:flutter_test/flutter_test.dart';

const String cart = r'''
import 'package:flutter/material.dart';

class CartPage extends StatelessWidget {
  const CartPage({super.key, this.total = 5});
  final int total;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text('Order total'),
        Text('Items: $total'),
        const Text('Payment failed'),
        ElevatedButton(onPressed: () {}, child: const Text('Pay')),
        Text('Twin'),
        Text('Twin'),
        Text.rich(TextSpan(text: 'rich')),
        const Column(children: [Text('Inside const')]),
      ],
    );
  }
}

class Banner2 extends StatelessWidget {
  const Banner2({super.key, this.title = const Text('Default title')});
  final Widget title;
  static const Widget fixed = Text('Fixed');

  @override
  Widget build(BuildContext context) => title;
}
''';

/// 1-based (line, column) of [needle] in [src].
(int, int) at(String src, String needle, {int nth = 1}) {
  var from = 0;
  var idx = -1;
  for (var i = 0; i < nth; i++) {
    idx = src.indexOf(needle, from);
    from = idx + 1;
  }
  expect(idx, isNonNegative, reason: needle);
  final before = src.substring(0, idx);
  final line = '\n'.allMatches(before).length + 1;
  return (line, idx - (before.lastIndexOf('\n') + 1) + 1);
}

XrayPick pick(
  String id,
  String type, {
  String? label,
  String screen = 'cart_page',
  (int, int)? loc,
  String file = 'ABS',
}) => XrayPick(
  id: id,
  widgetType: type,
  label: label,
  screen: screen,
  file: loc == null ? null : file,
  line: loc?.$1,
  column: loc?.$2,
);

void main() {
  late Directory dir;
  late File page;
  late File selection;

  String sel(List<XrayPick> picks) =>
      XraySelectionDocument.from(picks, now: DateTime.utc(2026, 1, 1)).toJsonString();

  Future<(int, String, String)> run(List<XrayPick> picks, [List<String> extra = const []]) async {
    final fixed = sel(picks).replaceAll('ABS', Uri.file(page.absolute.path).toString());
    selection.writeAsStringSync(fixed);
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await XrayCli.run(
      ['--selection', selection.path, '--path', '${dir.path}/lib', ...extra],
      out: out,
      err: err,
    );
    return (code, out.toString(), err.toString());
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('xray_sel_test');
    Directory('${dir.path}/lib').createSync(recursive: true);
    page = File('${dir.path}/lib/cart_page.dart')..writeAsStringSync(cart);
    selection = File('${dir.path}/selection.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('--selection', () {
    test('injects only the listed widgets (Text too) and ignores defaultTargets', () async {
      final (code, out, _) = await run([
        pick(
          'cart_page_text_payment_failed',
          'Text',
          label: 'Payment failed',
          loc: at(cart, 'Text(\'Payment failed'),
        ),
      ]);
      expect(code, 0);
      final src = page.readAsStringSync();
      expect(
        src,
        contains(
          "Semantics(identifier: 'cart_page_text_payment_failed', child: Text('Payment failed'))",
        ),
      );
      // The ElevatedButton and every other Text are untouched.
      expect('Semantics(identifier'.allMatches(src).length, 1);
      expect(src, contains('child: const Text(\'Pay\')'));
      expect(out, contains('Injected: 1'));
      expect(out, contains('Not found: 0'));
    });

    test('Text keeps const valid: enclosing const is dropped, nothing else', () async {
      await run([
        pick(
          'cart_page_text_inside',
          'Text',
          label: 'Inside const',
          loc: at(cart, "Text('Inside const"),
        ),
        pick(
          'cart_page_text_total',
          'Text',
          label: 'Order total',
          loc: at(cart, "Text('Order total"),
        ),
      ]);
      final src = page.readAsStringSync();
      expect(
        src,
        contains(
          "Column(children: [Semantics(identifier: 'cart_page_text_inside', child: Text('Inside const'))])",
        ),
      );
      expect(src, isNot(contains('const Column(children: [Semantics')));
      expect(
        src,
        contains("Semantics(identifier: 'cart_page_text_total', child: Text('Order total'))"),
      );
      expect(src, isNot(contains("const Text('Order total')")));
      expect('('.allMatches(src).length, ')'.allMatches(src).length);
    });

    test('const declarations and parameter defaults are skipped and reported', () async {
      final (_, out, _) = await run([
        pick('b_fixed', 'Text', label: 'Fixed', screen: 'banner2', loc: at(cart, "Text('Fixed")),
        pick(
          'b_title',
          'Text',
          label: 'Default title',
          screen: 'banner2',
          loc: at(cart, "Text('Default title"),
        ),
      ]);
      expect(page.readAsStringSync(), cart);
      expect(out, contains('Skipped (unsafe): 2'));
      expect(out, contains('inside a const declaration'));
      expect(out, contains('parameter default value'));
    });

    test('--mode key can still tag a parameter default', () async {
      await run(
        [
          pick(
            'b_title',
            'Text',
            label: 'Default title',
            screen: 'banner2',
            loc: at(cart, "Text('Default title"),
          ),
        ],
        ['--mode', 'key'],
      );
      expect(
        page.readAsStringSync(),
        contains("this.title = const Text(key: ValueKey('b_title'), 'Default title')"),
      );
    });

    test('without a location: unique screen/type/label match injects', () async {
      final (_, out, _) = await run([
        pick('cart_page_text_failed', 'Text', label: 'Payment failed'),
        pick('cart_page_text_items', 'Text', label: 'Items: 12'), // runtime text vs `Items: $total`
      ]);
      final src = page.readAsStringSync();
      expect(
        src,
        contains("Semantics(identifier: 'cart_page_text_failed', child: Text('Payment failed'))"),
      );
      expect(
        src,
        contains("Semantics(identifier: 'cart_page_text_items', child: Text('Items: \$total'))"),
      );
      expect(out, contains('Injected: 2'));
    });

    // Reported from an i18n app: the label comes from a translation lookup, so
    // it is never a literal in source and the label fallback cannot ever match.
    // The CLI used to blame the literal without saying why it would not be one.
    test('a label built at runtime says so instead of just "not found"', () async {
      final (_, out, _) = await run([
        pick('cart_page_button_login', 'GestureDetector', label: 'Sign in to your account'),
      ]);
      expect(out, contains('Not found: 1'));
      expect(out, contains('built at runtime'));
      expect(out, contains('--track-widget-creation'));
    });

    test('ambiguous and missing entries are skipped and reported, never guessed', () async {
      final (code, out, _) = await run([
        pick('cart_page_text_twin', 'Text', label: 'Twin'),
        pick('cart_page_text_gone', 'Text', label: 'Does not exist'),
        pick('cart_page_text_ok', 'Text', label: 'Payment failed'),
      ]);
      expect(code, 0);
      final src = page.readAsStringSync();
      expect('Semantics(identifier'.allMatches(src).length, 1);
      expect(out, contains('Ambiguous (skipped): 1'));
      expect(out, contains('Not found: 1'));
      expect(out, contains('Injected: 1'));
      expect(out, contains('[AMBIGUOUS] cart_page_text_twin'));
      expect(out, contains('[NOT FOUND] cart_page_text_gone'));
    });

    test('a stale location falls back to label within that file', () async {
      final (_, out, _) = await run([
        pick('cart_page_text_failed', 'Text', label: 'Payment failed', loc: (999, 1)),
      ]);
      expect(out, contains('Injected: 1'));
      expect(page.readAsStringSync(), contains("identifier: 'cart_page_text_failed'"));
    });

    test('a location in another checkout resolves by path suffix', () {
      final files = [
        XraySourceFile(
          path: 'lib/cart_page.dart',
          absolutePath: '/work/app/lib/cart_page.dart',
          source: cart,
        ),
        XraySourceFile(
          path: 'lib/a/other.dart',
          absolutePath: '/work/app/lib/a/other.dart',
          source: '',
        ),
      ];
      expect(
        XraySelectionMatcher.resolveFile('file:///Users/me/app/lib/cart_page.dart', files)?.path,
        'lib/cart_page.dart',
      );
      expect(
        XraySelectionMatcher.resolveFile('package:app/cart_page.dart', files)?.path,
        'lib/cart_page.dart',
      );
      expect(XraySelectionMatcher.resolveFile('file:///x/other.dart', files), isNull);
    });

    test('is idempotent: a second run (location now stale) changes nothing', () async {
      final picks = [
        pick(
          'cart_page_text_failed',
          'Text',
          label: 'Payment failed',
          loc: at(cart, "Text('Payment failed"),
        ),
        pick(
          'cart_page_text_total',
          'Text',
          label: 'Order total',
          loc: at(cart, "Text('Order total"),
        ),
      ];
      await run(picks);
      final first = page.readAsStringSync();
      final (_, out, _) = await run(picks);
      expect(page.readAsStringSync(), first);
      expect(out, contains('Injected: 0'));
      expect(out, contains('Already had an id (skipped): 2'));
      // Third time, fresh locations from the new file: still a no-op.
      final again = [
        pick(
          'cart_page_text_failed',
          'Text',
          label: 'Payment failed',
          loc: at(first, "Text('Payment failed"),
        ),
      ];
      final (_, out3, _) = await run(again);
      expect(page.readAsStringSync(), first);
      expect(out3, contains('Already had an id (skipped): 1'));
    });

    test('--dry-run reports the same summary and writes nothing', () async {
      final picks = [
        pick(
          'cart_page_text_failed',
          'Text',
          label: 'Payment failed',
          loc: at(cart, "Text('Payment failed"),
        ),
        pick('cart_page_text_gone', 'Text', label: 'nope'),
      ];
      final (code, out, _) = await run(picks, ['--dry-run']);
      expect(code, 0);
      expect(page.readAsStringSync(), cart);
      expect(out, contains('[dry-run]'));
      expect(out, contains('Would inject: 1'));
      expect(out, contains('Not found: 1'));
    });

    test('non-Text widgets work too, and several entries get unique ids', () async {
      final (_, out, _) = await run([
        pick('cart_page_pay', 'ElevatedButton', label: 'Pay', loc: at(cart, 'ElevatedButton(')),
        pick('cart_page_pay', 'Text', label: 'Order total', loc: at(cart, "Text('Order total")),
      ]);
      final src = page.readAsStringSync();
      expect(src, contains("identifier: 'cart_page_pay'"));
      expect(src, contains("identifier: 'cart_page_pay_2'"));
      expect(out, contains('Injected: 2'));
    });

    test('named constructors (Text.rich) match their location', () async {
      final (_, out, _) = await run([
        pick('cart_page_rich', 'Text', loc: at(cart, 'rich(TextSpan')),
      ]);
      expect(out, contains('Injected: 1'));
      expect(page.readAsStringSync(), contains("child: Text.rich(TextSpan(text: 'rich'))"));
    });

    test('bad input: missing file, invalid JSON, wrong version', () async {
      final err = StringBuffer();
      expect(await XrayCli.run(['--selection', '${dir.path}/nope.json'], err: err), 1);
      expect(err.toString(), contains('cannot read selection file'));

      selection.writeAsStringSync('not json');
      final err2 = StringBuffer();
      expect(await XrayCli.run(['--selection', selection.path], err: err2), 1);
      expect(err2.toString(), contains('invalid selection file'));

      selection.writeAsStringSync('{"version": 99, "entries": []}');
      final err3 = StringBuffer();
      expect(await XrayCli.run(['--selection', selection.path], err: err3), 1);
      expect(err3.toString(), contains('newer'));

      expect(await XrayCli.run(['--selection'], err: StringBuffer()), 1);
    });

    test('without --selection the catalog path is unchanged (Text untouched)', () async {
      final out = StringBuffer();
      expect(await XrayCli.run(['--path', '${dir.path}/lib'], out: out), 0);
      final src = page.readAsStringSync();
      expect(src, contains("identifier: 'cart_page_elevated_button_pay'"));
      // Only the ElevatedButton got an identifier; no Text was wrapped.
      expect('Semantics(identifier'.allMatches(src).length, 1);
      expect(out.toString(), contains('Identifiers generated: 1'));
    });
  });

  group('label matching', () {
    test('equal, interpolated, and different', () {
      expect(XraySelectionMatcher.labelMatches('Pay', 'Pay'), isTrue);
      expect(XraySelectionMatcher.labelMatches(r'Hi $name!', 'Hi Sam!'), isTrue);
      expect(XraySelectionMatcher.labelMatches(r'${a} of ${b}', '1 of 2'), isTrue);
      expect(XraySelectionMatcher.labelMatches('Pay', 'Pay now'), isFalse);
      expect(XraySelectionMatcher.labelMatches(null, null), isTrue);
      expect(XraySelectionMatcher.labelMatches(null, 'x'), isFalse);
    });
  });
}
