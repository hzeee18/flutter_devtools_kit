// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

class _Kinds extends StatefulWidget {
  const _Kinds();

  @override
  State<_Kinds> createState() => _KindsState();
}

class _KindsState extends State<_Kinds> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  int _nav = 0;
  String? _drop = 'a';
  bool _check = false;
  bool _switch = false;
  int _radio = 1;
  double _slider = 0.3;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Kinds'),
      actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.add), tooltip: 'Add')],
      bottom: TabBar(
        controller: _tabs,
        tabs: const [
          Tab(text: 'First tab'),
          Tab(text: 'Second tab'),
        ],
      ),
    ),
    endDrawer: Drawer(
      child: ListTile(title: const Text('End drawer item'), onTap: () {}),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _nav,
      onDestinationSelected: (i) => setState(() => _nav = i),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home), label: 'Nav home'),
        NavigationDestination(icon: Icon(Icons.search), label: 'Nav search'),
      ],
    ),
    body: Builder(
      builder: (context) => TabBarView(
        controller: _tabs,
        children: [
          ListView(
            children: [
              Checkbox(value: _check, onChanged: (v) => setState(() => _check = v!)),
              Switch(value: _switch, onChanged: (v) => setState(() => _switch = v)),
              Radio<int>(
                value: 1,
                groupValue: _radio,
                onChanged: (v) => setState(() => _radio = v!),
              ),
              Slider(value: _slider, onChanged: (v) => setState(() => _slider = v)),
              DropdownButton<String>(
                value: _drop,
                items: const [
                  DropdownMenuItem(value: 'a', child: Text('Drop A')),
                  DropdownMenuItem(value: 'b', child: Text('Drop B')),
                ],
                onChanged: (v) => setState(() => _drop = v),
              ),
              MenuAnchor(
                menuChildren: [MenuItemButton(onPressed: () {}, child: const Text('Anchor item'))],
                builder: (context, c, _) =>
                    TextButton(onPressed: c.open, child: const Text('Open anchor')),
              ),
              Tooltip(
                message: 'Tip text',
                child: TextButton(onPressed: () {}, child: const Text('Tip')),
              ),
              TextButton(
                onPressed: () => showDatePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2030),
                  initialDate: DateTime(2026, 5, 10),
                ),
                child: const Text('Open date'),
              ),
              TextButton(
                onPressed: () => showTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 9, minute: 30),
                ),
                child: const Text('Open time'),
              ),
              TextButton(
                onPressed: () => ScaffoldMessenger.of(context).showMaterialBanner(
                  MaterialBanner(
                    content: const Text('Banner'),
                    actions: [TextButton(onPressed: () {}, child: const Text('Banner action'))],
                  ),
                ),
                child: const Text('Open banner'),
              ),
              TextButton(
                onPressed: () => showMenu<int>(
                  context: context,
                  position: const RelativeRect.fromLTRB(100, 100, 0, 0),
                  items: const [PopupMenuItem<int>(value: 1, child: Text('showMenu item'))],
                ),
                child: const Text('Open showMenu'),
              ),
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => SimpleDialog(
                    title: const Text('Simple'),
                    children: [SimpleDialogOption(onPressed: () {}, child: const Text('Opt A'))],
                  ),
                ),
                child: const Text('Open simple'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: Center(
                        child: ElevatedButton(onPressed: () {}, child: const Text('Pushed page')),
                      ),
                    ),
                  ),
                ),
                child: const Text('Push page'),
              ),
              SizedBox(
                height: 120,
                child: GridView.count(
                  crossAxisCount: 2,
                  children: [
                    for (var i = 0; i < 4; i++)
                      ElevatedButton(onPressed: () {}, child: Text('Grid $i')),
                  ],
                ),
              ),
              SizedBox(
                height: 80,
                child: PageView(
                  children: [
                    Center(
                      child: TextButton(onPressed: () {}, child: const Text('Page view one')),
                    ),
                  ],
                ),
              ),
              Stack(
                children: [
                  Hero(
                    tag: 'h',
                    child: ElevatedButton(onPressed: () {}, child: const Text('Hero button')),
                  ),
                ],
              ),
            ],
          ),
          ListView.builder(
            itemCount: 3,
            itemBuilder: (_, i) => ListTile(title: Text('Builder row $i'), onTap: () {}),
          ),
        ],
      ),
    ),
  );
}

Widget _app() => const FlutterDevtoolsKit(
  config: DevtoolsConfig(),
  child: MaterialApp(home: _Kinds()),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app());
}

List<XrayNode> _scan() {
  Devtools.xray.rescan();
  return Devtools.xray.result.nodes;
}

Iterable<String> _types(Iterable<XrayNode> nodes) => nodes.map((n) => '${n.widgetType}:${n.label}');

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  testWidgets('page kinds: app bar, tabs, nav bar, inputs, grid, page view, stack/hero', (
    tester,
  ) async {
    await _tall(tester);
    final nodes = _scan();
    expect(
      _types(nodes),
      containsAll(<String>[
        'IconButton:Add',
        'Tab:First tab',
        'Tab:Second tab',
        'NavigationDestination:Nav home',
        'NavigationDestination:Nav search',
        'Checkbox:null',
        'Switch:null',
        'Radio:null',
        'Slider:null',
        'DropdownButton:Drop A',
        'ElevatedButton:Grid 0',
        'TextButton:Page view one',
        'ElevatedButton:Hero button',
      ]),
    );
    // A tab is one row, not Tab + InkWell + GestureDetector.
    expect(nodes.where((n) => n.label == 'First tab'), hasLength(1));
    expect(nodes.every((n) => n.layer == XrayLayer.page && !n.covered), isTrue);
  });

  testWidgets('TabBarView: the second tab page is listed after switching', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Second tab'));
    await tester.pumpAndSettle();
    final nodes = _scan();
    expect(_types(nodes), contains('ListTile:Builder row 0'));
    expect(_types(nodes), isNot(contains('Checkbox:null')));
  });

  testWidgets('date picker dialog', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Open date'));
    await _settle(tester);
    final nodes = _scan().where((n) => n.layer == XrayLayer.dialog);
    expect(_types(nodes), containsAll(<String>['TextButton:Cancel', 'TextButton:OK']));
    expect(_types(nodes), contains('IconButton:Next month'));
    expect(nodes.any((n) => n.label == '10'), isTrue); // a day cell
    expect(_scan().where((n) => n.layer == XrayLayer.page).every((n) => n.covered), isTrue);
  });

  testWidgets('time picker dialog', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Open time'));
    await _settle(tester);
    final nodes = _scan().where((n) => n.layer == XrayLayer.dialog);
    expect(_types(nodes), containsAll(<String>['TextButton:Cancel', 'TextButton:OK']));
    expect(nodes.any((n) => n.label == 'AM'), isTrue);
  });

  testWidgets('SimpleDialog option', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Open simple'));
    await _settle(tester);
    final nodes = _scan().where((n) => n.layer == XrayLayer.dialog);
    expect(_types(nodes), ['SimpleDialogOption:Opt A']);
  });

  testWidgets('MaterialBanner action sits on the banner surface, page stays live', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Open banner'));
    await _settle(tester);
    final nodes = _scan();
    final action = nodes.firstWhere((n) => n.label == 'Banner action');
    expect(action.layer, XrayLayer.banner);
    expect(action.covered, isFalse);
    expect(nodes.firstWhere((n) => n.label == 'Open date').covered, isFalse);
  });

  testWidgets('showMenu entries', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Open showMenu'));
    await _settle(tester);
    final menu = _scan().where((n) => n.layer == XrayLayer.menu);
    expect(_types(menu), ['PopupMenuItem:showMenu item']);
  });

  testWidgets('open DropdownButton lists its items on the menu surface', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Drop A'));
    await _settle(tester);
    final menu = _scan().where((n) => n.layer == XrayLayer.menu);
    expect(_types(menu), ['DropdownMenuItem:Drop A', 'DropdownMenuItem:Drop B']);
    expect(menu.every((n) => !n.covered), isTrue);
  });

  testWidgets('MenuAnchor items are listed; the page is not covered (no barrier)', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Open anchor'));
    await _settle(tester);
    final nodes = _scan();
    final item = nodes.firstWhere((n) => n.label == 'Anchor item');
    expect(item.widgetType, 'MenuItemButton');
    expect(item.layer, XrayLayer.menu);
    expect(nodes.firstWhere((n) => n.label == 'Open date').covered, isFalse);
  });

  testWidgets('a visible tooltip does not hide or cover its trigger', (tester) async {
    await _tall(tester);
    final gesture = await tester.startGesture(tester.getCenter(find.text('Tip')));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Tip text'), findsOneWidget);
    final nodes = _scan();
    final trigger = nodes.firstWhere((n) => n.label == 'Tip');
    expect(trigger.covered, isFalse);
    // The framework-built bubble is listed (so it can be located), on its own surface.
    final bubble = nodes.where((n) => n.layer == XrayLayer.tooltip);
    expect(bubble.map((n) => n.widgetType), ['TooltipBubble']);
    expect(bubble.single.label, 'Tip text');
    await gesture.up();
  });

  testWidgets('end drawer', (tester) async {
    await _tall(tester);
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openEndDrawer();
    await _settle(tester);
    final nodes = _scan();
    final item = nodes.firstWhere((n) => n.label == 'End drawer item');
    expect(item.layer, XrayLayer.drawer);
    expect(item.covered, isFalse);
    expect(nodes.firstWhere((n) => n.label == 'Open date').covered, isTrue);
  });

  testWidgets('a pushed page replaces the previous page in the inventory', (tester) async {
    await _tall(tester);
    await tester.tap(find.text('Push page'));
    await tester.pumpAndSettle();
    final nodes = _scan();
    expect(_types(nodes), ['ElevatedButton:Pushed page']);
  });

  testWidgets('legacy BottomNavigationBar items are listed', (tester) async {
    await tester.pumpWidget(
      FlutterDevtoolsKit(
        config: const DevtoolsConfig(),
        child: MaterialApp(
          home: Scaffold(
            bottomNavigationBar: BottomNavigationBar(
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Bottom home'),
                BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Bottom me'),
              ],
            ),
          ),
        ),
      ),
    );
    final nodes = _scan();
    expect(nodes.where((n) => n.label == 'Bottom home'), hasLength(1));
    expect(nodes.where((n) => n.label == 'Bottom me'), hasLength(1));
  });

  testWidgets('nested Navigator content is listed', (tester) async {
    await tester.pumpWidget(
      FlutterDevtoolsKit(
        config: const DevtoolsConfig(),
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TextButton(onPressed: () {}, child: const Text('Outer')),
                Expanded(
                  child: Navigator(
                    onGenerateRoute: (_) => MaterialPageRoute<void>(
                      builder: (_) => Center(
                        child: ElevatedButton(onPressed: () {}, child: const Text('Inner')),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_types(_scan()), containsAll(<String>['TextButton:Outer', 'ElevatedButton:Inner']));
  });
}
