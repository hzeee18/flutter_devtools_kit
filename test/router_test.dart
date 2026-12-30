import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_devtools_kit/src/router/ui/router_tab.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stand-in for go_router's `GoRouterState` (no dependency).
class _FakeGoState {
  final Uri uri = Uri.parse('/users/42?tab=posts');
  final Map<String, String> pathParameters = const {'id': '42'};
  final Object? extra = const {'from': 'home'};
  final String? name = 'user';
}

/// Stand-ins for auto_route's `Parameters` / `RouteData` / `AutoRoutePage`.
class _FakeParams {
  const _FakeParams(this.rawMap);
  final Map<String, dynamic> rawMap;
}

class _FakeRouteData {
  const _FakeRouteData();
  final String name = 'ProfileRoute';
  final String match = '/profile/7';
  final _FakeParams pathParams = const _FakeParams({'id': 7});
  final _FakeParams queryParams = const _FakeParams({'edit': true});
  final Object? args = const {'userName': 'Ann'};
}

class _FakeAutoPage extends Page<void> {
  const _FakeAutoPage() : super(name: 'ProfileRoute');
  final _FakeRouteData routeData = const _FakeRouteData();
  @override
  Route<void> createRoute(BuildContext context) => throw UnimplementedError();
}

class _Args {
  const _Args(this.id);
  final int id;
  Map<String, Object?> toJson() => {'id': id};
}

Route<void> page(String? name, {Object? arguments}) => MaterialPageRoute<void>(
  settings: RouteSettings(name: name, arguments: arguments),
  builder: (_) => const SizedBox(),
);

void main() {
  late RouterStore store;
  late DevtoolsNavigatorObserver observer;

  setUp(() {
    Devtools.reset();
    store = RouterStore();
    observer = DevtoolsNavigatorObserver(store: store);
  });
  tearDown(Devtools.reset);

  group('observer + store', () {
    test('records push / pop / replace / remove and keeps the stack right', () {
      final home = page('/');
      final a = page('/a');
      final b = page('/b');
      final c = page('/c');
      observer.didPush(home, null);
      observer.didPush(a, home);
      observer.didPush(b, a);
      expect(store.stack.map((e) => e.name), ['/', '/a', '/b']);
      expect(store.stack.map((e) => e.depth), [0, 1, 2]);
      expect(store.current!.name, '/b');
      expect(store.stack.where((e) => e.isCurrent), hasLength(1));

      observer.didPop(b, a);
      expect(store.stack.map((e) => e.name), ['/', '/a']);
      expect(store.current!.name, '/a');

      observer.didReplace(newRoute: c, oldRoute: a);
      expect(store.stack.map((e) => e.name), ['/', '/c']);
      expect(store.stack.last.depth, 1);
      expect(store.stack.last.isCurrent, isTrue);

      observer.didPush(a, c);
      observer.didRemove(c, home);
      expect(store.stack.map((e) => e.name), ['/', '/a']);
      expect(store.stack.map((e) => e.depth), [0, 1]);

      final h = store.history;
      expect(h.map((e) => e.type), [
        RouteEventType.push,
        RouteEventType.push,
        RouteEventType.push,
        RouteEventType.pop,
        RouteEventType.replace,
        RouteEventType.push,
        RouteEventType.remove,
      ]);
      expect(h[3].name, '/b');
      expect(h[3].previousName, '/a');
      expect(h[4].previousName, '/a');
      expect(h[2].previousName, '/a');
      expect(h[2].depth, 2);
      expect(h[6].depth, 1, reason: 'depth when it was removed');
      expect(h[2].isCurrent, isTrue);
      expect(h[3].isCurrent, isFalse);
      // Event ids are unique.
      expect(h.map((e) => e.id).toSet(), hasLength(h.length));
    });

    test('a new first route (previousRoute null) replaces a stale stack', () {
      observer.didPush(page('/'), null);
      observer.didPush(page('/old'), null);
      expect(store.stack.map((e) => e.name), ['/old']);
    });

    test('pop of an unknown route is still recorded', () {
      observer.didPop(page('/ghost'), null);
      expect(store.history.single.type, RouteEventType.pop);
      expect(store.stack, isEmpty);
    });

    test('unnamed routes fall back to the route type', () {
      observer.didPush(page(null), null);
      expect(store.current!.name, contains('MaterialPageRoute'));
    });

    test('history ring buffer caps, the live stack does not', () {
      store.configure(const RouterInspectorConfig(maxHistory: 3));
      final routes = [for (var i = 0; i < 5; i++) page('/r$i')];
      for (var i = 0; i < routes.length; i++) {
        observer.didPush(routes[i], i == 0 ? null : routes[i - 1]);
      }
      expect(store.history.map((e) => e.name), ['/r2', '/r3', '/r4']);
      expect(store.stack, hasLength(5));
      store.configure(const RouterInspectorConfig(maxHistory: 2));
      expect(store.history, hasLength(2));
      store.clearHistory();
      expect(store.history, isEmpty);
      expect(store.stack, hasLength(5));
    });

    test('observerInstalled flips when an observer is created', () {
      final fresh = RouterStore();
      expect(fresh.observerInstalled, isFalse);
      DevtoolsNavigatorObserver(store: fresh);
      expect(fresh.observerInstalled, isTrue);
    });

    test('named navigators keep separate stacks', () {
      final nested = DevtoolsNavigatorObserver(navigatorName: 'shell', store: store);
      observer.didPush(page('/'), null);
      nested.didPush(page('/tab1'), null);
      expect(store.stacks.keys, ['root', 'shell']);
      expect(store.stacks['shell']!.single.navigator, 'shell');
    });

    test('defaults to Devtools.router and honours Devtools.init config', () {
      Devtools.init(const DevtoolsConfig(router: RouterInspectorConfig(maxHistory: 1)));
      final o = DevtoolsNavigatorObserver();
      expect(Devtools.router.observerInstalled, isTrue);
      o.didPush(page('/1'), null);
      o.didPush(page('/2'), null);
      expect(Devtools.router.history.single.name, '/2');
    });
  });

  group('param extraction', () {
    test('navigator arguments become pretty JSON', () {
      observer.didPush(
        page(
          '/detail',
          arguments: {
            'id': 5,
            'tags': ['a'],
          },
        ),
        null,
      );
      final e = store.current!;
      expect(e.arguments, {
        'id': 5,
        'tags': ['a'],
      });
      expect(e.argumentsText, contains('"id": 5'));
      expect(e.argumentsText, contains('\n'));
      expect(e.source, RouteSource.navigator);
    });

    test('objects with toJson and plain objects are encoded', () {
      observer.didPush(page('/o', arguments: const _Args(9)), null);
      expect(store.current!.argumentsText, contains('"id": 9'));
      observer.didPush(page('/s', arguments: 'hello'), null);
      expect(store.current!.argumentsText, 'hello');
    });

    test('a path-like name yields location and query params', () {
      observer.didPush(page('/search?q=dart&page=2'), null);
      final e = store.current!;
      expect(e.location, '/search?q=dart&page=2');
      expect(e.queryParams, {'q': 'dart', 'page': '2'});
    });

    test('go_router page heuristic splits path and query params', () {
      observer.didPush(
        page('/users/:id', arguments: <String, String>{'id': '42', 'tab': 'posts'}),
        null,
      );
      final e = store.current!;
      expect(e.source, RouteSource.goRouter);
      expect(e.pathParams, {'id': '42'});
      expect(e.queryParams, {'tab': 'posts'});
      expect(e.location, '/users/42?tab=posts');
    });

    test('RouteDetails.fromState reads a go_router-like state', () {
      final d = RouteDetails.fromState(_FakeGoState())!;
      expect(d.source, RouteSource.goRouter);
      expect(d.location, '/users/42?tab=posts');
      expect(d.pathParams, {'id': '42'});
      expect(d.queryParams, {'tab': 'posts'});
      expect(d.extra, {'from': 'home'});
    });

    test('RouteDetails.fromState reads auto_route-like route data', () {
      final d = RouteDetails.fromState(const _FakeRouteData())!;
      expect(d.source, RouteSource.autoRoute);
      expect(d.name, 'ProfileRoute');
      expect(d.location, '/profile/7');
      expect(d.pathParams, {'id': '7'});
      expect(d.queryParams, {'edit': 'true'});
      expect(d.arguments, {'userName': 'Ann'});
    });

    test('fromState is safe on unknown objects', () {
      expect(RouteDetails.fromState(null), isNull);
      expect(RouteDetails.fromState(42), isNull);
      expect(RouteDetails.fromState(Object()), isNull);
    });

    test('an auto_route page (settings.routeData) is detected without a hook', () {
      final route = MaterialPageRoute<void>(
        settings: const _FakeAutoPage(),
        builder: (_) => const SizedBox(),
      );
      observer.didPush(route, null);
      final e = store.current!;
      expect(e.source, RouteSource.autoRoute);
      expect(e.pathParams, {'id': '7'});
      expect(e.argumentsText, contains('Ann'));
    });

    test('stateExtractor hook wins and fills only what it returns', () {
      store.configure(
        RouterInspectorConfig(stateExtractor: (route) => RouteDetails.fromState(_FakeGoState())),
      );
      observer.didPush(page('/users/:id'), null);
      final e = store.current!;
      expect(e.source, RouteSource.goRouter);
      expect(e.location, '/users/42?tab=posts');
      expect(e.pathParams, {'id': '42'});
      expect(e.extra, {'from': 'home'});
      expect(e.extraText, contains('"from": "home"'));
      expect(e.name, 'user');
    });

    test('a throwing hook falls back to built-in parsing', () {
      store.configure(RouterInspectorConfig(stateExtractor: (_) => throw StateError('boom')));
      observer.didPush(page('/x', arguments: {'a': 1}), null);
      expect(store.current!.name, '/x');
      expect(store.current!.arguments, {'a': 1});
    });

    test('fillTemplate encodes values', () {
      expect(RouteParser.fillTemplate('/f/:name', {'name': 'a b'}, {'k': 'v w'}), '/f/a%20b?k=v+w');
    });

    test('toText lists everything', () {
      observer.didPush(page('/x', arguments: {'a': 1}), page('/'));
      final text = store.current!.toText();
      expect(text, contains('Route: /x'));
      expect(text, contains('Event: push'));
      expect(text, contains('Previous: /'));
      expect(text, contains('"a": 1'));
    });
  });

  group('RouteFilter (pure)', () {
    late List<RouteEntry> entries;
    setUp(() {
      final home = page('/');
      final user = page('/users/:id', arguments: <String, String>{'id': '42', 'tab': 'posts'});
      final detail = page('/detail', arguments: {'sku': 'ABC-1'});
      observer
        ..didPush(home, null)
        ..didPush(user, home)
        ..didPush(detail, user)
        ..didPop(detail, user)
        ..didReplace(newRoute: page('/settings'), oldRoute: user);
      entries = store.history;
    });

    test('empty filter keeps everything in order', () {
      expect(RouteFilter.apply(entries, const RouteFilter()), entries);
    });

    test('by type', () {
      final pops = RouteFilter.apply(entries, const RouteFilter(types: {RouteEventType.pop}));
      expect(pops.map((e) => e.name), ['/detail']);
      final two = RouteFilter.apply(
        entries,
        const RouteFilter(types: {RouteEventType.push, RouteEventType.replace}),
      );
      expect(two, hasLength(4));
    });

    test('by name, param value, argument value (case-insensitive)', () {
      expect(RouteFilter.apply(entries, const RouteFilter(query: 'SETTINGS')), hasLength(1));
      expect(
        RouteFilter.apply(entries, const RouteFilter(query: '42')).map((e) => e.name),
        everyElement('/users/:id'),
      );
      expect(RouteFilter.apply(entries, const RouteFilter(query: 'abc-1')), hasLength(2));
      expect(RouteFilter.apply(entries, const RouteFilter(query: 'tab=posts')), isNotEmpty);
    });

    test('type and query combine', () {
      final r = RouteFilter.apply(
        entries,
        const RouteFilter(types: {RouteEventType.pop}, query: 'abc'),
      );
      expect(r.single.type, RouteEventType.pop);
      expect(
        RouteFilter.apply(entries, const RouteFilter(types: {RouteEventType.pop}, query: 'zzz')),
        isEmpty,
      );
    });
  });

  group('page', () {
    Widget host(RouterStore s, {Locale? locale}) => MaterialApp(
      home: DevtoolsThemeScope(
        theme: DevtoolsTheme.dark,
        child: DevtoolsStringsScope(
          strings: DevtoolsStrings.forLocale(locale),
          child: Scaffold(body: RouterTab(store: s)),
        ),
      ),
    );

    testWidgets('empty state without observer (en + id)', (tester) async {
      final s = RouterStore();
      await tester.pumpWidget(host(s));
      expect(find.textContaining('DevtoolsNavigatorObserver()'), findsOneWidget);
      expect(find.textContaining('Router inspector is off'), findsOneWidget);
      await tester.pumpWidget(host(s, locale: const Locale('id')));
      expect(find.textContaining('belum aktif'), findsOneWidget);
    });

    testWidgets('observer installed but no routes: empty stack hint', (tester) async {
      final s = RouterStore();
      DevtoolsNavigatorObserver(store: s);
      await tester.pumpWidget(host(s));
      expect(find.byKey(const ValueKey<String>('devtools_router_not_installed')), findsNothing);
      expect(find.text('No routes recorded yet.'), findsOneWidget);
    });

    testWidgets('stack rendered, current highlighted, updates live', (tester) async {
      final s = RouterStore();
      final o = DevtoolsNavigatorObserver(store: s);
      final home = page('/');
      final detail = page('/detail', arguments: {'id': 5});
      o
        ..didPush(home, null)
        ..didPush(detail, home);
      await tester.pumpWidget(host(s));
      expect(find.text('Stack'), findsOneWidget);
      expect(find.text('2 routes'), findsOneWidget);
      expect(find.text('#0'), findsOneWidget);
      expect(find.text('#1'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('devtools_router_current_row')), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      // Top of the stack comes first.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey<String>('devtools_router_depth_2'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey<String>('devtools_router_depth_1'))).dy,
        ),
      );

      o.didPop(detail, home);
      await tester.pump();
      expect(find.text('1 route'), findsOneWidget);
      expect(find.text('Pop'), findsWidgets);
    });

    testWidgets('history filter chips and search work', (tester) async {
      final s = RouterStore();
      final o = DevtoolsNavigatorObserver(store: s);
      final home = page('/');
      final detail = page('/detail', arguments: {'sku': 'XYZ-9'});
      o
        ..didPush(home, null)
        ..didPush(detail, home)
        ..didPop(detail, home);
      await tester.pumpWidget(host(s));
      expect(find.text('3 events'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_router_filter_pop')));
      await tester.pump();
      expect(find.text('1 event'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_router_filter_pop')));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey<String>('devtools_router_search')), 'xyz');
      await tester.pump();
      expect(find.text('2 events'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey<String>('devtools_router_search')), 'nope');
      await tester.pump();
      expect(find.text('No matching events.'), findsOneWidget);
    });

    testWidgets('detail shows params, arguments, and copies', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map<Object?, Object?>)['text']! as String);
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final s = RouterStore(
        config: RouterInspectorConfig(
          stateExtractor: (_) => RouteDetails.fromState(_FakeGoState()),
        ),
      );
      final o = DevtoolsNavigatorObserver(store: s);
      o.didPush(page('/users/:id'), null);
      await tester.pumpWidget(host(s));

      await tester.tap(find.text('user').first);
      await tester.pumpAndSettle();
      expect(find.text('Path params'), findsOneWidget);
      expect(find.text('Query params'), findsOneWidget);
      expect(find.text('Extra'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('devtools_router_path_params')), findsOneWidget);
      expect(find.textContaining('id: 42', findRichText: true), findsOneWidget);
      expect(find.textContaining('tab: posts', findRichText: true), findsOneWidget);
      expect(find.textContaining('"from": "home"'), findsOneWidget);
      expect(find.text('/users/42?tab=posts'), findsOneWidget);

      await tester.tap(find.byTooltip('Copy route name'));
      await tester.pump();
      expect(copied.last, 'user');
      await tester.tap(find.byTooltip('Copy route details'));
      await tester.pump();
      expect(copied.last, contains('Path params:'));
      expect(copied.last, contains('id: 42'));

      // Fold the extra block.
      await tester.tap(find.text('Extra'));
      await tester.pump();
      expect(find.textContaining('"from": "home"'), findsNothing);
    });

    testWidgets('detail without values says so', (tester) async {
      final s = RouterStore();
      DevtoolsNavigatorObserver(store: s).didPush(page('/plain'), null);
      await tester.pumpWidget(host(s));
      await tester.tap(find.text('/plain').first);
      await tester.pumpAndSettle();
      expect(find.text('No parsed values for this route.'), findsOneWidget);
    });

    testWidgets('monospace for paths, UI font for labels', (tester) async {
      final s = RouterStore();
      final o = DevtoolsNavigatorObserver(store: s);
      o.didPush(page('/users/:id', arguments: <String, String>{'id': '42'}), null);
      await tester.pumpWidget(host(s));
      final t = DevtoolsTheme.dark;
      final name = tester.widget<Text>(find.text('/users/:id').first);
      expect(name.style!.fontFamily, t.fontFamily);
      final stackLabel = tester.widget<Text>(find.text('Stack'));
      expect(stackLabel.style!.fontFamily, isNot(t.fontFamily));
      final count = tester.widget<Text>(find.text('1 route'));
      expect(count.style!.fontFamily, isNot(t.fontFamily));
    });
  });

  group('wired into the overlay', () {
    testWidgets('Router radial item opens the Router page with a live Navigator', (tester) async {
      final observer = DevtoolsNavigatorObserver();
      await tester.pumpWidget(
        FlutterDevtoolsKit(
          config: const DevtoolsConfig(),
          child: MaterialApp(
            navigatorObservers: [observer],
            routes: {'/second': (_) => const Scaffold(body: Text('second page'))},
            home: Builder(
              builder: (c) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      Navigator.of(c).pushNamed('/second', arguments: {'hello': 'world'}),
                  child: const Text('go'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(Devtools.router.stack.map((e) => e.name), ['/', '/second']);

      await tester.tap(find.byKey(const ValueKey<String>('devtools_radial_main')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_radial_item_router')));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Stack'), findsOneWidget);
      expect(find.text('/second'), findsWidgets);
      expect(find.text('2 routes'), findsOneWidget);
    });
  });
}
