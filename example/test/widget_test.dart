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
}
