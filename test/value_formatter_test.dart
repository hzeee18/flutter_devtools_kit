import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

enum OrderStatus { active, done }

class WithToJson {
  const WithToJson(this.id, this.name);
  final int id;
  final String name;
  Map<String, Object?> toJson() => {'id': id, 'name': name, 'status': OrderStatus.active};
}

class WithToMap {
  Map<String, Object?> toMap() => {'k': 'v'};
}

class OnlyToString {
  const OnlyToString(this.id);
  final int id;
  @override
  String toString() => 'OnlyToString(id: $id)';
}

class Plain {
  const Plain();
}

class Throws {
  String toJson() => throw StateError('nope');
  @override
  String toString() => 'Throws!';
}

class BadToString {
  @override
  String toString() => throw StateError('bad');
}

String stripHints(String text) => text; // text never contains hints

void main() {
  group('DevtoolsValueFormatter.format', () {
    test('primitives are shown as is', () {
      expect(DevtoolsValueFormatter.format(null).text, 'null');
      expect(DevtoolsValueFormatter.format(42).text, '42');
      expect(DevtoolsValueFormatter.format(1.5).text, '1.5');
      expect(DevtoolsValueFormatter.format(true).text, 'true');
      expect(DevtoolsValueFormatter.format('hello').text, 'hello');
      expect(DevtoolsValueFormatter.format('hello').kind, ValueKind.primitive);
      expect(DevtoolsValueFormatter.format(double.nan).text, 'NaN');
    });

    test('a JSON string is pretty-printed', () {
      expect(DevtoolsValueFormatter.format('{"a":1}').text, '{\n  "a": 1\n}');
    });

    test('maps and lists become pretty JSON, recursively', () {
      final f = DevtoolsValueFormatter.format({
        'id': 1,
        'tags': ['a', 'b'],
        'profile': {'x': null},
      });
      expect(f.kind, ValueKind.structured);
      expect(f.text, '''{
  "id": 1,
  "tags": [
    "a",
    "b"
  ],
  "profile": {
    "x": null
  }
}''');
      expect(f.typeName, isNull);
      expect(DevtoolsValueFormatter.format(<Object?>[]).text, '[]');
      expect(DevtoolsValueFormatter.format(<String, Object?>{}).text, '{}');
    });

    test('an object with toJson() is resolved through it, recursively', () {
      final f = DevtoolsValueFormatter.format(const WithToJson(1, 'Budi'));
      expect(f.kind, ValueKind.json);
      expect(f.typeName, 'WithToJson');
      expect(f.text, contains('"id": 1'));
      expect(f.text, contains('"name": "Budi"'));
      expect(f.text, contains('"status": "active"')); // nested enum
      expect(f.hasOpaque, isFalse);
    });

    test('toMap() is the second chance', () {
      final f = DevtoolsValueFormatter.format(WithToMap());
      expect(f.kind, ValueKind.json);
      expect(f.text, '{\n  "k": "v"\n}');
    });

    test('a throwing toJson falls back to toString', () {
      final f = DevtoolsValueFormatter.format(Throws());
      expect(f.text, 'Throws!');
      expect(f.kind, ValueKind.text);
    });

    test('enums show their name', () {
      final f = DevtoolsValueFormatter.format(OrderStatus.done);
      expect(f.text, 'done');
      expect(f.kind, ValueKind.enumValue);
      expect(f.typeName, 'OrderStatus');
    });

    test('a useful toString is used and the type is reported', () {
      final f = DevtoolsValueFormatter.format(const OnlyToString(7));
      expect(f.text, 'OnlyToString(id: 7)');
      expect(f.kind, ValueKind.text);
      expect(f.typeName, 'OnlyToString');
      expect(f.hasOpaque, isFalse);
    });

    test('the default toString is flagged as opaque', () {
      final f = DevtoolsValueFormatter.format(const Plain());
      expect(f.text, "Instance of 'Plain'");
      expect(f.kind, ValueKind.opaque);
      expect(f.opaqueTypes, ['Plain']);
      final nested = DevtoolsValueFormatter.format({'a': const Plain(), 'b': const Plain()});
      expect(nested.opaqueTypes, ['Plain']);
      expect(nested.hasOpaque, isTrue);
    });

    test('never throws, even when toString does', () {
      final f = DevtoolsValueFormatter.format(BadToString());
      expect(f.text, contains('BadToString'));
      expect(DevtoolsValueFormatter.format(<Object?>[BadToString()]).text, contains('BadToString'));
    });

    test('cycles are cut with a marker', () {
      final a = <String, Object?>{'name': 'a'};
      a['self'] = a;
      final list = <Object?>[];
      list.add(list);
      final f = DevtoolsValueFormatter.format(a);
      expect(f.text, contains('<cycle: '));
      expect(DevtoolsValueFormatter.format(list).text, contains('<cycle: '));
    });

    test('deep structures are truncated', () {
      Object? deep = 'leaf';
      for (var i = 0; i < 40; i++) {
        deep = {'n': deep};
      }
      final f = DevtoolsValueFormatter.format(deep);
      expect(f.truncated, isTrue);
      expect(f.text, contains('<max depth reached'));
      expect(f.text, isNot(contains('leaf')));
    });

    test('wide and long values are capped', () {
      final wide = List<int>.generate(1000, (i) => i);
      final f = DevtoolsValueFormatter.format(wide, maxItems: 10);
      expect(f.truncated, isTrue);
      expect(f.text, contains('... more items'));
      final long = DevtoolsValueFormatter.format('x' * 50000);
      expect(long.truncated, isTrue);
      expect(long.text.length, lessThan(20100));
      expect(long.text, contains('more chars'));
    });

    test('inline is one compact line', () {
      expect(
        DevtoolsValueFormatter.inline({
          'a': 1,
          'b': [1, 2],
        }),
        '{"a":1,"b":[1,2]}',
      );
      expect(DevtoolsValueFormatter.inline('plain'), 'plain');
    });

    test('lines joined without hints equal the copied text', () {
      final f = DevtoolsValueFormatter.format({
        'id': 1,
        'tags': ['a'],
        'user': const WithToJson(2, 'x'),
      });
      expect(f.lines.map((l) => l.text).join('\n'), f.text);
      expect(f.text, isNot(contains('//')));
      expect(stripHints(f.text), isNot(contains('// ')));
    });
  });

  group('type labels', () {
    String label(Object? v) => DevtoolsValueFormatter.typeLabel(v);

    test('primitives and null', () {
      expect(label(1), 'int');
      expect(label(1.5), 'double');
      expect(label('x'), 'String');
      expect(label(true), 'bool');
      expect(label(null), 'null');
    });

    test('collections keep generics and use the public name', () {
      expect(label(<String>['a']), 'List<String>');
      expect(label(<String, Object?>{'a': 1}), 'Map<String, Object?>');
      expect(label(<String, dynamic>{'a': 1}), 'Map<String, dynamic>');
      expect(label({'a': 1}), 'Map<String, int>');
      expect(label(<int>{1}), 'Set<int>');
      expect(label(<Map<String, int>>[{}]), 'List<Map<String, int>>');
    });

    test('VM internals are normalised', () {
      final internals = <Object>[
        <int>[1].toList(),
        {'a': 1},
        {'a': 1}.keys.toList(growable: false),
        List<int>.filled(2, 0),
        const <int>[1],
        const {'a': 1},
      ];
      for (final v in internals) {
        final l = label(v);
        expect(l.startsWith('_'), isFalse, reason: '$l (${v.runtimeType})');
        expect(l, matches(RegExp(r'^(List|Map)(<.*>)?$')));
      }
      expect(label({'a': 1}.map((k, v) => MapEntry(k, v.toString()))), 'Map<String, String>');
      // Lazy iterables report the element type.
      expect(label([1, 2].map((e) => e.toString())), 'Iterable<String>');
    });

    test('enums, models', () {
      expect(label(OrderStatus.active), 'OrderStatus (enum)');
      expect(label(const WithToJson(1, 'a')), 'WithToJson');
      expect(label(const Plain()), 'Plain');
    });

    test('lines carry the type of the value on them', () {
      final f = DevtoolsValueFormatter.format({
        'id': 1,
        'name': 'Budi',
        'active': true,
        'tags': ['a', 'b'],
        'profile': <String, dynamic>{'age': null},
        'status': OrderStatus.active,
        'user': const OnlyToString(3),
      });
      String? typeOf(String needle) => f.lines
          .firstWhere((l) => l.text.contains(needle), orElse: () => const TypedLine(''))
          .type;
      expect(typeOf('"id"'), 'int');
      expect(typeOf('"name"'), 'String');
      expect(typeOf('"active"'), 'bool');
      expect(typeOf('"tags"'), 'List<String>');
      expect(typeOf('"profile"'), 'Map<String, dynamic>');
      expect(typeOf('"age"'), 'null');
      expect(typeOf('"status"'), 'OrderStatus (enum)');
      expect(typeOf('"user"'), 'OnlyToString');
      // Closing brackets carry no type.
      expect(f.lines.last.text, '}');
      expect(f.lines.last.type, isNull);
      // A model resolved through toJson is labelled with the model's type.
      final m = DevtoolsValueFormatter.format({'u': const WithToJson(1, 'x')});
      expect(m.lines.firstWhere((l) => l.text.contains('"u"')).type, 'WithToJson');
    });

    test('top-level labels', () {
      expect(DevtoolsValueFormatter.format(3).typeLabel, 'int');
      expect(DevtoolsValueFormatter.format(OrderStatus.done).typeLabel, 'OrderStatus (enum)');
      expect(DevtoolsValueFormatter.format(null).lines.single.type, 'null');
    });
  });

  group('DevtoolsValueView', () {
    Widget host(Widget child) => MaterialApp(
      home: DevtoolsThemeScope(
        theme: DevtoolsTheme.dark,
        child: DevtoolsStringsScope(
          strings: const DevtoolsStringsEn(),
          child: Scaffold(body: child),
        ),
      ),
    );

    String visibleText(WidgetTester tester) {
      final sel = tester.widget<SelectableText>(find.byType(SelectableText));
      return sel.textSpan!.toPlainText();
    }

    setUp(Devtools.reset);
    tearDown(Devtools.reset);

    testWidgets('renders values monospace and `// Type` hints italic in the UI font', (
      tester,
    ) async {
      final f = DevtoolsValueFormatter.format({'id': 1, 'name': 'Budi', 'ok': null});
      await tester.pumpWidget(host(DevtoolsValueView(value: f)));
      final text = visibleText(tester);
      expect(text, contains('"id": 1'));
      expect(text, contains('// int'));
      expect(text, contains('// String'));
      expect(text, contains('// null'));
      expect(text, contains('// Map<String, Object?>'));

      final root = tester.widget<SelectableText>(find.byType(SelectableText)).textSpan!;
      final spans = <TextSpan>[];
      root.visitChildren((s) {
        if (s is TextSpan) spans.add(s);
        return true;
      });
      final hint = spans.firstWhere((s) => s.text == '// int');
      expect(hint.style!.fontStyle, FontStyle.italic);
      expect(hint.style!.color, DevtoolsTheme.dark.textMuted);
      expect(hint.style!.fontFamily, isNot(DevtoolsTheme.dark.fontFamily));
      expect(hint.style!.fontSize, lessThan(DevtoolsTheme.dark.typeScale.code.size));
      final value = spans.firstWhere((s) => (s.text ?? '').contains('"id"'));
      expect(value.style!.fontFamily, DevtoolsTheme.dark.fontFamily);
    });

    testWidgets('showTypes: false hides them', (tester) async {
      final f = DevtoolsValueFormatter.format({'id': 1});
      await tester.pumpWidget(host(DevtoolsValueView(value: f, showTypes: false)));
      expect(visibleText(tester), isNot(contains('//')));
    });

    testWidgets('DevtoolsConfig.showValueTypes: false hides them; the toggle brings them back', (
      tester,
    ) async {
      Devtools.init(const DevtoolsConfig(showValueTypes: false));
      expect(Devtools.valueTypes.value, isFalse);
      final f = DevtoolsValueFormatter.format({'id': 1});
      await tester.pumpWidget(
        host(
          Column(
            children: [
              const DevtoolsTypesToggle(),
              DevtoolsValueView(value: f),
            ],
          ),
        ),
      );
      expect(visibleText(tester), isNot(contains('//')));
      await tester.tap(find.byTooltip('Show value types'));
      await tester.pump();
      expect(visibleText(tester), contains('// int'));
      await tester.tap(find.byTooltip('Hide value types'));
      await tester.pump();
      expect(visibleText(tester), isNot(contains('//')));
    });

    testWidgets('opaque values get the hint with the type name (en + id)', (tester) async {
      final f = DevtoolsValueFormatter.format(const Plain());
      await tester.pumpWidget(host(DevtoolsValueView(value: f)));
      expect(find.textContaining('Plain has no readable fields'), findsOneWidget);
      expect(find.textContaining('toJson()'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: DevtoolsStringsScope(
            strings: const DevtoolsStringsId(),
            child: Scaffold(body: DevtoolsValueView(value: f)),
          ),
        ),
      );
      expect(find.textContaining('Plain tidak punya field'), findsOneWidget);
    });

    testWidgets('narrow screens: the hint wraps instead of overflowing', (tester) async {
      tester.view.physicalSize = const Size(220, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final f = DevtoolsValueFormatter.format({
        'a_rather_long_key_name': 'a rather long value that needs room',
      });
      await tester.pumpWidget(host(DevtoolsValueView(value: f)));
      expect(tester.takeException(), isNull);
    });

    testWidgets('typed rows show key, value and a hint; copy helpers stay clean', (tester) async {
      await tester.pumpWidget(
        host(const DevtoolsTypedRow(keyText: 'id', valueText: '42', type: 'int')),
      );
      final text = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .textSpan!
          .toPlainText();
      expect(text, 'id: 42   // int');
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        c,
      ) async {
        if (c.method == 'Clipboard.setData') {
          copied.add((c.arguments as Map<Object?, Object?>)['text']! as String);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      // The data used by copy actions (entry text / body text) has no hints.
      final f = DevtoolsValueFormatter.format({'id': 42});
      await Clipboard.setData(ClipboardData(text: f.text));
      expect(copied.single, isNot(contains('//')));
    });
  });
}
