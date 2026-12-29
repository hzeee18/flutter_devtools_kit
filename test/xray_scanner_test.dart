import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Semantics(
            identifier: 'login_submit',
            child: ElevatedButton(onPressed: () {}, child: const Text('Login')),
          ),
          ElevatedButton(
            key: const ValueKey<String>('forgot_key'),
            onPressed: () {},
            child: const Text('Forgot'),
          ),
          TextButton(onPressed: () {}, child: const Text('Skip for now')),
          const TextField(decoration: InputDecoration(hintText: 'Email address')),
          const Text('not actionable'),
        ],
      ),
    );
  }
}

void main() {
  testWidgets('extracts Semantics ids, ValueKeys and flags missing ones', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    final result = const XrayScanner().scan(
      tester.element(find.byType(LoginPage)),
      viewport: const Size(800, 600),
    );

    final byType = <String, List<XrayNode>>{};
    for (final n in result.nodes) {
      byType.putIfAbsent(n.widgetType, () => <XrayNode>[]).add(n);
    }

    final semantics = byType['ElevatedButton']!.firstWhere((n) => n.hasSemantics);
    expect(semantics.semanticsId, 'login_submit');
    expect(semantics.idType, XrayIdType.semantics);
    expect(semantics.primaryId, 'login_submit');
    expect(semantics.screenName, 'login_page');

    final keyed = byType['ElevatedButton']!.firstWhere((n) => n.hasKey);
    expect(keyed.keyId, 'forgot_key');
    expect(keyed.idType, XrayIdType.valueKey);

    final missing = result.nodes.where((n) => !n.hasId).toList();
    expect(missing.map((n) => n.widgetType), containsAll(<String>['TextButton', 'TextField']));
    expect(missing.map((n) => n.widgetType), isNot(contains('Text')));

    final skip = missing.firstWhere((n) => n.widgetType == 'TextButton');
    expect(skip.suggestedId, 'login_page_text_button_skip_for_now');
    expect(skip.label, 'Skip for now');
    expect(skip.badgePrefix, 'MISSING');

    final field = missing.firstWhere((n) => n.widgetType == 'TextField');
    expect(field.label, 'Email address'); // static hint only, never typed text

    expect(result.total, 4);
    expect(result.hasIdCount, 2);
    expect(result.missingCount, 2);
  });

  testWidgets('does not double-report widgets inside composite buttons', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ElevatedButton(onPressed: () {}, child: const Text('Only one')),
        ),
      ),
    );
    final result = const XrayScanner().scan(
      tester.element(find.byType(Scaffold)),
      viewport: const Size(800, 600),
    );
    expect(result.nodes.where((n) => n.widgetType == 'InkWell'), isEmpty);
    expect(result.nodes.where((n) => n.widgetType == 'ElevatedButton'), hasLength(1));
  });

  testWidgets('filters: has id / missing id / search', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    final result = const XrayScanner().scan(
      tester.element(find.byType(LoginPage)),
      viewport: const Size(800, 600),
    );
    expect(result.filtered(XrayFilter.all, ''), hasLength(4));
    expect(result.filtered(XrayFilter.hasId, ''), hasLength(2));
    expect(result.filtered(XrayFilter.missingId, ''), hasLength(2));
    expect(result.filtered(XrayFilter.all, 'FORGOT').single.keyId, 'forgot_key');
    expect(result.filtered(XrayFilter.missingId, 'text_field'), hasLength(1));
  });
}
