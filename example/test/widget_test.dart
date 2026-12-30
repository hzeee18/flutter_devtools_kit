import 'package:devtools_kit_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('example home renders under the devtools wrapper', (tester) async {
    await tester.pumpWidget(const FlutterDevtoolsKit(child: ExampleApp()));
    await tester.pump();
    expect(find.text('Devtools Kit'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('devtools_radial_main')), findsOneWidget);
  });

  testWidgets('example routes show up in the Router inspector store', (tester) async {
    await tester.pumpWidget(const FlutterDevtoolsKit(child: ExampleApp()));
    await tester.pump();
    final goDeep = find.text('Deep route /shop/phones/item/42?color=red');
    await tester.scrollUntilVisible(goDeep, 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(goDeep);
    await tester.pump();
    await tester.tap(goDeep);
    await tester.pumpAndSettle();
    final stack = Devtools.router.stack;
    expect(stack.map((e) => e.name), ['/', '/shop/phones/item/42?color=red&size=m']);
    expect(stack.last.queryParams, {'color': 'red', 'size': 'm'});
    expect(stack.last.argumentsText, contains('"level": 1'));
  });

  testWidgets('example has a Text worth selecting (Xray all-widgets + pick)', (tester) async {
    await tester.pumpWidget(const FlutterDevtoolsKit(child: ExampleApp()));
    await tester.pump();
    final total = find.text('Order total: 42.00');
    await tester.scrollUntilVisible(total, 200, scrollable: find.byType(Scrollable).first);
    final result = const XrayScanner().scan(
      tester.element(find.byType(HomePage)),
      includeOffscreen: true,
      includeAllWidgets: true,
    );
    final node = result.nodes.firstWhere(
      (n) => n.widgetType == 'Text' && n.label == 'Order total: 42.00',
    );
    final c = XrayController()..pick(node);
    addTearDown(c.dispose);
    expect(c.pickCount, 1);
    final entry = c.buildSelection().entries.single;
    expect(entry.widgetType, 'Text');
    expect(entry.label, 'Order total: 42.00');
    if (entry.hasLocation) expect(entry.file, endsWith('example/lib/main.dart'));
  });
}
