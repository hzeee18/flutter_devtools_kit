import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for a design-system component. `Autocomplete` builds the actual
/// `TextFormField` itself, inside `packages/flutter`, and is neither a default
/// target nor an atomic composite - the same shape as a `GestureDetector`
/// built inside a package's `AppButton`.
class ComponentPage extends StatelessWidget {
  const ComponentPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Autocomplete<String>(optionsBuilder: (_) => const <String>['a']));
  }
}

XrayScanResult scan(WidgetTester tester, Type page) =>
    const XrayScanner().scan(tester.element(find.byType(page)), viewport: const Size(800, 600));

Future<void> openInventory(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey<String>('devtools_radial_main')));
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

  testWidgets('a control a package built anchors on the app widget above it', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ComponentPage()));
    await tester.pumpAndSettle();
    if (!XraySourceLocator.isAvailable) return;

    final node = scan(
      tester,
      ComponentPage,
    ).nodes.firstWhere((n) => n.widgetType == 'TextFormField');

    // The control itself has no app source; the component around it does.
    expect(node.anchorType, 'Autocomplete');
    expect(node.hasSource, isTrue);
    expect(node.sourceFile, endsWith('test/xray_package_widget_test.dart'));
    expect(node.injectable, isTrue);
    expect(node.canGenerate, isTrue);

    // The location is the app's own call, not something inside the package.
    final line = File(
      node.sourceFile!.replaceFirst('file://', ''),
    ).readAsLinesSync()[node.sourceLine! - 1];
    expect(line.substring(node.sourceColumn! - 1), startsWith('Autocomplete<String>('));

    // The export carries the component, so the CLI injects into that call.
    final pick = node.toPick();
    expect(pick.widgetType, 'Autocomplete');
    expect(pick.hasLocation, isTrue);

    // The suggested id has to name what the id is injected into. Naming the
    // tapped widget would promise a gesture_detector to whoever reads the id
    // later, for something that actually lands on the component.
    expect(node.suggestedId, contains('autocomplete'));
    expect(node.suggestedId, isNot(contains('text_form_field')));
    expect(pick.id, node.suggestedId);
  });

  testWidgets('no app widget near it: no location, and it says so', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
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
    await tester.pumpAndSettle();
    if (!XraySourceLocator.isAvailable) return;

    // A calendar cell is built entirely by Flutter, several routes away from
    // anything the app wrote: the walk must not reach out and anchor it on the
    // page around it.
    final cell = scan(tester, MaterialApp).nodes.firstWhere(
      (n) => n.layer == XrayLayer.dialog && n.label == '10' && n.widgetType == 'GestureDetector',
    );
    expect(cell.hasSource, isFalse);
    expect(cell.anchorType, isNull);
    expect(cell.canGenerate, isFalse);
    expect(cell.toPick().hasLocation, isFalse);
  });

  testWidgets('a widget the app wrote itself is never anchored', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextButton(onPressed: () {}, child: const Text('Mine')),
        ),
      ),
    );
    if (!XraySourceLocator.isAvailable) return;

    final node = scan(tester, Scaffold).nodes.firstWhere((n) => n.widgetType == 'TextButton');
    expect(node.anchorType, isNull);
    expect(node.hasSource, isTrue);
    expect(node.canGenerate, isTrue);
  });

  testWidgets('picking a widget with no source warns before the export', (tester) async {
    await tester.pumpWidget(
      FlutterDevtoolsKit(
        config: const DevtoolsConfig(),
        child: MaterialApp(
          home: Builder(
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
      ),
    );
    await tester.tap(find.text('Open date'));
    await tester.pumpAndSettle();
    if (!XraySourceLocator.isAvailable) return;
    Devtools.xray.rescan();
    await tester.pump();

    final cell = Devtools.xray.result.nodes.firstWhere(
      (n) => n.layer == XrayLayer.dialog && n.label == '10' && n.widgetType == 'GestureDetector',
    );
    expect(cell.canGenerate, isFalse, reason: 'a calendar cell exists in no app source');
    Devtools.xray.pick(cell);

    await openInventory(tester);
    expect(find.byKey(const ValueKey<String>('devtools_xray_pick_no_source')), findsOneWidget);
    expect(find.textContaining('without a source location'), findsOneWidget);
  });

  // Measured on a real design system: the GestureDetector inside an AppButton
  // sits 24 ancestors below it, and ~21 of those are Flutter's own Material /
  // Ink plumbing - a fixed cost any component built on InkWell pays. So the
  // walk has to reach far. But distance alone cannot say whether what it found
  // is the component or the page around it: a legitimate anchor measured 24
  // hops, an illegitimate one 50. Size can: the component wraps its control
  // tightly (1.0x - 1.26x of its area), the page does not (19.6x, 187x).
  testWidgets('a widget far bigger than the control is the page, not the component', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: <Widget>[
              Stepper(
                steps: const <Step>[Step(title: Text('One'), content: SizedBox(height: 10))],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (!XraySourceLocator.isAvailable) return;

    // Stepper builds its own Continue / Cancel buttons; the only app source is
    // the Stepper(...) call, 50 ancestors up and ~20x the button's area.
    // Anchoring there would collapse Continue and Cancel onto one entry.
    final buttons = scan(
      tester,
      Scaffold,
    ).nodes.where((n) => n.label == 'CONTINUE' || n.label == 'Continue').toList();
    expect(buttons, isNotEmpty, reason: 'Stepper builds its own buttons');
    for (final b in buttons) {
      expect(b.anchorType, isNot('Stepper'));
      expect(b.canGenerate, isFalse);
    }
  });

  // The reported failure, reproduced locally: a budget that does not clear the
  // plumbing between the control and the component leaves exactly the symptom
  // that was filed - no type, no location, nothing generatable.
  testWidgets('too small a hop budget is what produced the reported failure', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ComponentPage()));
    await tester.pumpAndSettle();
    if (!XraySourceLocator.isAvailable) return;

    addTearDown(() => XrayScanner.debugAncestorAnchorHops = 64);
    XrayScanner.debugAncestorAnchorHops = 4;
    final starved = scan(
      tester,
      ComponentPage,
    ).nodes.firstWhere((n) => n.widgetType == 'TextFormField');
    expect(starved.anchorType, isNull);
    expect(starved.hasSource, isFalse);
    expect(starved.canGenerate, isFalse);

    XrayScanner.debugAncestorAnchorHops = 64;
    final fed = scan(
      tester,
      ComponentPage,
    ).nodes.firstWhere((n) => n.widgetType == 'TextFormField');
    expect(fed.anchorType, 'Autocomplete');
    expect(fed.canGenerate, isTrue);
  });
}
