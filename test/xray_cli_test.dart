import 'dart:io';

import 'package:flutter_devtools_kit/src/xray/cli/xray_cli.dart';
import 'package:flutter_devtools_kit/src/xray/cli/xray_cli_models.dart';
import 'package:flutter_devtools_kit/src/xray/cli/xray_transformer.dart';
import 'package:flutter_test/flutter_test.dart';

XrayFileReport run(
  String src, {
  XrayGenerationMode mode = XrayGenerationMode.semantics,
  String path = 'lib/login_page.dart',
}) => XrayTransformer.transform(source: src, filePath: path, mode: mode);

const String page = '''
import 'package:flutter/material.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      ElevatedButton(onPressed: () {}, child: const Text('Login')),
      TextField(decoration: InputDecoration(hintText: 'Email')),
    ]);
  }
}
''';

void main() {
  group('semantics mode', () {
    test('wraps widgets with deterministic snake_case identifiers', () {
      final r = run(page);
      expect(r.edits.map((e) => e.generatedId), <String>[
        'login_page_elevated_button_login',
        'login_page_text_field_email',
      ]);
      expect(
        r.updatedSource,
        contains(
          "Semantics(identifier: 'login_page_elevated_button_login', child: ElevatedButton(",
        ),
      );
      expect(
        r.updatedSource,
        contains("Semantics(identifier: 'login_page_text_field_email', child: TextField("),
      );
      // Balanced parens: each wrapper is closed.
      expect('('.allMatches(r.updatedSource).length, ')'.allMatches(r.updatedSource).length);
    });

    test('is idempotent: second run changes nothing', () {
      final first = run(page);
      final second = run(first.updatedSource);
      expect(second.edits, isEmpty);
      expect(second.updatedSource, first.updatedSource);
      expect(second.existingSkipped, 2);
      // And a third time, for good measure.
      expect(run(second.updatedSource).updatedSource, first.updatedSource);
    });

    test('is deterministic', () {
      expect(run(page).updatedSource, run(page).updatedSource);
    });

    test('const safety: removes the widget const and every enclosing const', () {
      const src = '''
class A extends StatelessWidget {
  Widget build(BuildContext c) => const Padding(
        padding: EdgeInsets.all(8),
        child: TextButton(onPressed: null, child: Text('Go')),
      );
  Widget other() => Column(children: const [TextButton(onPressed: null, child: Text('Two'))]);
  Widget third() => const TextButton(onPressed: null, child: Text('Three'));
}
''';
      final r = run(src, path: 'lib/a.dart');
      expect(r.edits, hasLength(3));
      expect(r.updatedSource, isNot(contains('const Padding')));
      expect(r.updatedSource, isNot(contains('const [')));
      expect(r.updatedSource, isNot(contains('const TextButton')));
      // Untouched const text children stay const-able and unchanged.
      expect(r.updatedSource, contains("Text('Go')"));
      expect(r.edits.every((e) => e.strippedConst), isTrue);
      // Still idempotent after const surgery.
      expect(run(r.updatedSource, path: 'lib/a.dart').edits, isEmpty);
    });

    test('skips widgets inside const declarations it cannot rewrite', () {
      const src = '''
class A {
  static const w = TextButton(onPressed: null, child: Text('x'));
  static const list = [TextButton(onPressed: null, child: Text('y'))];
}
''';
      final r = run(src, path: 'lib/a.dart');
      expect(r.edits, isEmpty);
      expect(r.updatedSource, src);
    });

    test('skips widgets that already have a key or an identified Semantics', () {
      const src = '''
class A extends StatelessWidget {
  Widget build(BuildContext c) => Column(children: [
        ElevatedButton(key: const ValueKey('x'), onPressed: () {}, child: Text('a')),
        Semantics(identifier: 'manual', child: TextButton(onPressed: () {}, child: Text('b'))),
      ]);
}
''';
      final r = run(src, path: 'lib/a.dart');
      expect(r.edits, isEmpty);
      expect(r.existingSkipped, 2);
    });

    test('duplicates get _1, _2 and never collide with existing ids', () {
      const src = '''
class Cart extends StatelessWidget {
  Widget build(BuildContext c) => Column(children: [
        Semantics(identifier: 'cart_text_button_save_1', child: Container()),
        TextButton(onPressed: () {}, child: Text('Save')),
        TextButton(onPressed: () {}, child: Text('Save')),
      ]);
}
''';
      final ids = run(src, path: 'lib/cart.dart').edits.map((e) => e.generatedId).toList();
      expect(ids, hasLength(2));
      expect(ids.toSet(), hasLength(2));
      expect(ids, isNot(contains('cart_text_button_save_1')));
    });

    test('ignores code in comments and strings', () {
      const src = '''
// ElevatedButton(onPressed: () {}, child: Text('c'))
/* TextButton(onPressed: () {}, child: Text('d')) */
const s = "ElevatedButton(onPressed: null)";
class A {}
''';
      expect(run(src, path: 'lib/a.dart').edits, isEmpty);
    });
  });

  group('key mode', () {
    test('injects key: const ValueKey and is idempotent', () {
      final r = run(page, mode: XrayGenerationMode.key);
      expect(
        r.updatedSource,
        contains(
          "ElevatedButton(key: const ValueKey('login_page_elevated_button_login'), onPressed",
        ),
      );
      expect(run(r.updatedSource, mode: XrayGenerationMode.key).edits, isEmpty);
    });

    test('inside a const context uses ValueKey without a second const', () {
      const src = '''
class A extends StatelessWidget {
  Widget build(BuildContext c) => const TextButton(onPressed: null, child: Text('Go'));
}
''';
      final r = run(src, mode: XrayGenerationMode.key, path: 'lib/a.dart');
      expect(r.updatedSource, contains("const TextButton(key: ValueKey('a_text_button_go'), "));
      expect(r.updatedSource, isNot(contains('const ValueKey')));
    });
  });

  group('runner', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('xray_cli_test');
      Directory('${dir.path}/lib/generated').createSync(recursive: true);
      File('${dir.path}/lib/login_page.dart').writeAsStringSync(page);
      File('${dir.path}/lib/model.g.dart').writeAsStringSync(page);
      File('${dir.path}/lib/generated/x.dart').writeAsStringSync(page);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('--dry-run writes nothing', () async {
      final out = StringBuffer();
      final code = await XrayCli.run(['--dry-run', '--path', '${dir.path}/lib'], out: out);
      expect(code, 0);
      expect(File('${dir.path}/lib/login_page.dart').readAsStringSync(), page);
      expect(out.toString(), contains('Identifiers planned: 2'));
    });

    test('writes once, skips generated files, second run is a no-op', () async {
      final out = StringBuffer();
      expect(await XrayCli.run(['--path', '${dir.path}/lib'], out: out), 0);
      final written = File('${dir.path}/lib/login_page.dart').readAsStringSync();
      expect(written, contains('Semantics(identifier:'));
      expect(File('${dir.path}/lib/model.g.dart').readAsStringSync(), page);
      expect(File('${dir.path}/lib/generated/x.dart').readAsStringSync(), page);

      final out2 = StringBuffer();
      expect(await XrayCli.run(['--path', '${dir.path}/lib'], out: out2), 0);
      expect(File('${dir.path}/lib/login_page.dart').readAsStringSync(), written);
      expect(out2.toString(), contains('Identifiers generated: 0'));
    });

    test('--mode key and errors', () async {
      expect(
        await XrayCli.run(['--mode', 'key', '--path', '${dir.path}/lib'], out: StringBuffer()),
        0,
      );
      expect(File('${dir.path}/lib/login_page.dart').readAsStringSync(), contains('ValueKey('));

      final err = StringBuffer();
      expect(await XrayCli.run(['--mode', 'bogus'], err: err), 1);
      expect(err.toString(), contains('Invalid --mode'));
      expect(await XrayCli.run(['--path', '${dir.path}/missing'], err: StringBuffer()), 1);
      expect(await XrayCli.run(['--nope'], err: StringBuffer()), 1);
    });
  });
}
