import 'dart:async';
import 'dart:io' show HttpClient;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

const String _api = 'https://jsonplaceholder.typicode.com';

void main() {
  // Everything runs inside one zone so `print` capture works and Flutter
  // doesn't report a zone mismatch.
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // Install capture hooks as early as possible so nothing is missed.
      // Console capture (debugPrint, print, Flutter errors) is OFF by default;
      // switch it on here or at runtime from the Logs screen.
      Devtools.init(
        const DevtoolsConfig(
          network: NetworkConfig(maxEntries: 300),
          logs: LogsConfig(
            captureConsole: false,
            mutePatterns: ['/heartbeat/'],
            // Rotating log files that survive a crash / kill
            // (Logs > more > Log files).
            enableFileLog: true,
            // Aligned, colored console lines for Devtools.log. ANSI is forced
            // on because IDE run consoles render colors (auto-detect says no
            // on a phone).
            prettyConsole: true,
            ansiColors: true,
            // Shown in the crash report header.
            extraReportInfo: {'App version': '1.0.0 (1)'},
          ),
          // Theming: the default dark debugger theme is used. One real override:
          theme: DevtoolsTheme(accent: Color(0xFFFFB454)),
          // Or follow the host app, or go light:
          // theme: DevtoolsTheme.fromMaterialTheme(Theme.of(context)),  // needs a context
          // theme: DevtoolsTheme.light(),
          // Plug share_plus here if you want a native share sheet:
          // onShare: (text, {subject}) => Share.share(text, subject: subject),
        ),
      );

      await _registerDatabases();

      runApp(
        FlutterDevtoolsKit(
          enabled: !kReleaseMode,
          allowInRelease: false,
          child: const ExampleApp(),
        ),
      );
    },
    (error, stack) =>
        Devtools.log('Uncaught', level: LogLevel.error, error: error, stackTrace: stack),
    zoneSpecification: Devtools.zoneSpecification,
  );
}

Future<void> _registerDatabases() async {
  final db = await openDatabase(
    p.join(await getDatabasesPath(), 'devtools_example.db'),
    version: 1,
    onCreate: (db, v) => db.execute(
      'CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, created_at TEXT)',
    ),
  );
  if ((Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM notes')) ?? 0) == 0) {
    for (final t in <String>['Buy milk', 'Write tests', 'Ship it']) {
      await db.insert('notes', {'title': t, 'created_at': DateTime.now().toIso8601String()});
    }
  }
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('user_name', 'Demo');
  await prefs.setBool('onboarded', true);

  DbLens.register('Notes DB', db);
  DbLens.registerSharedPreferences('App Prefs', prefs);
}

/// Router inspector: add this to `MaterialApp.navigatorObservers` (and to
/// `GoRouter(observers: [...])` if you use go_router).
final DevtoolsNavigatorObserver _routerObserver = DevtoolsNavigatorObserver();

/// Stand-in for a real Bloc, so the log shows a realistic name.
class CartBloc {}

class SettingsArgs {
  const SettingsArgs({required this.section, required this.verbose});
  final String section;
  final bool verbose;

  // Anything with toJson() is shown as pretty JSON in the Router detail.
  Map<String, Object?> toJson() => {'section': section, 'verbose': verbose};
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Devtools Kit Example',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      navigatorObservers: [_routerObserver],
      // A named route.
      routes: {'/settings': (_) => const RoutePage()},
      // A deep, path-like route: '/shop/phones/item/42?color=red'. The query
      // string is parsed into "Query params" by the Router inspector.
      onGenerateRoute: (settings) {
        final name = settings.name ?? '';
        if (name.startsWith('/shop/')) {
          return MaterialPageRoute<void>(settings: settings, builder: (_) => const RoutePage());
        }
        return null;
      },
      home: const HomePage(),
    );
  }
}

/// Generic page that shows its route and lets you go deeper, so the stack in
/// the Router inspector grows and shrinks.
class RoutePage extends StatelessWidget {
  const RoutePage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = ModalRoute.of(context)!.settings;
    final depth = (settings.arguments is Map ? (settings.arguments! as Map)['level'] : null) ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(settings.name ?? 'route')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('name: ${settings.name}'),
          Text('arguments: ${settings.arguments}'),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pushNamed(
              '/shop/level-${(depth as int) + 1}',
              arguments: <String, Object?>{'level': depth + 1},
            ),
            child: const Text('Push deeper'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pushReplacementNamed(
              '/settings',
              arguments: const SettingsArgs(section: 'replaced', verbose: false),
            ),
            child: const Text('Replace with /settings'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Pop'),
          ),
          const Text('Open the Router icon in the floating menu to see the stack.'),
        ],
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Dio with the devtools interceptor. Add it last.
  final Dio _dio = Dio(BaseOptions(baseUrl: _api))..interceptors.add(DevtoolsDioInterceptor());
  // package:http wrapper.
  final http.Client _http = DevtoolsHttpClient();
  String _status = 'Ready';

  @override
  void dispose() {
    _dio.close();
    _http.close();
    super.dispose();
  }

  Future<void> _run(String name, Future<void> Function() task) async {
    setState(() => _status = '$name ...');
    try {
      await task();
      setState(() => _status = '$name OK');
      Devtools.log('$name OK', tag: 'demo');
    } catch (e, st) {
      setState(() => _status = '$name failed');
      Devtools.log('$name failed', level: LogLevel.error, tag: 'demo', error: e, stackTrace: st);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Devtools Kit')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(_status, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          const _Section('Network'),
          ElevatedButton(
            onPressed: () => _run('Dio GET', () => _dio.get<dynamic>('/posts/1')),
            child: const Text('Dio GET /posts/1'),
          ),
          ElevatedButton(
            onPressed: () => _run(
              'Dio POST',
              () => _dio.post<dynamic>(
                '/posts',
                data: {'title': 'hello', 'body': 'devtools', 'userId': 1},
                options: Options(headers: {'Authorization': 'Bearer demo-token'}),
              ),
            ),
            child: const Text('Dio POST /posts (Authorization masked)'),
          ),
          ElevatedButton(
            onPressed: () => _run('Dio 404', () => _dio.get<dynamic>('/does-not-exist')),
            child: const Text('Dio 404'),
          ),
          ElevatedButton(
            onPressed: () => _run('http GET', () => _http.get(Uri.parse('$_api/users/1'))),
            child: const Text('package:http GET /users/1'),
          ),
          ElevatedButton(
            onPressed: () => _run('dart:io GET', () async {
              final client = HttpClient();
              final req = await client.getUrl(Uri.parse('$_api/todos/1'));
              final res = await req.close();
              await res.drain<void>();
              client.close();
            }),
            child: const Text('Raw dart:io HttpClient GET'),
          ),
          const _Section('Network Simulation'),
          const Text(
            'Turn it on from the menu (Simulation), or use a button below, then fire '
            'a request above. Simulated rows get a SIM pill in Network.',
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => Devtools.networkSim
                  ..update(const SimRules(delay: SimDelayRule.slow3g))
                  ..setEnabled(true),
                child: const Text('Slow 3G'),
              ),
              OutlinedButton(
                onPressed: () => Devtools.networkSim
                  ..update(const SimRules(offline: true))
                  ..setEnabled(true),
                child: const Text('Offline'),
              ),
              OutlinedButton(
                onPressed: () => Devtools.networkSim
                  ..update(
                    const SimRules(
                      error: SimErrorRule(enabled: true, statusCode: 503, body: '{"error":"down"}'),
                    ),
                  )
                  ..setEnabled(true),
                child: const Text('Force 503'),
              ),
              OutlinedButton(
                onPressed: () => Devtools.networkSim
                  ..update(
                    const SimRules(
                      mock: SimMockRule(enabled: true, body: '{"id":1,"title":"mocked post"}'),
                    ),
                  )
                  ..setEnabled(true),
                child: const Text('Mock post'),
              ),
              OutlinedButton(
                onPressed: () => Devtools.networkSim.reset(),
                child: const Text('Simulation off'),
              ),
            ],
          ),
          const _Section('Logs'),
          Wrap(
            spacing: 8,
            children: [
              for (final level in LogLevel.values)
                OutlinedButton(
                  onPressed: () => Devtools.log(
                    'A ${level.name} message',
                    level: level,
                    tag: 'demo',
                    error: level == LogLevel.error ? StateError('demo error') : null,
                    stackTrace: level == LogLevel.error ? StackTrace.current : null,
                  ),
                  child: Text(level.name),
                ),
            ],
          ),
          OutlinedButton(
            onPressed: () {
              debugPrint('debugPrint line (captured only if console capture is on)');
              debugPrint('heartbeat tick (muted by config pattern)');
            },
            child: const Text('debugPrint'),
          ),
          const _Section('Crash report'),
          ElevatedButton(
            onPressed: () {
              Devtools.log('About to fail', level: LogLevel.warning, tag: 'demo');
              Devtools.log(
                'Checkout failed',
                level: LogLevel.error,
                tag: 'demo',
                error: StateError('payment declined'),
                stackTrace: StackTrace.current,
              );
              Clipboard.setData(ClipboardData(text: Devtools.buildReport()));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Crash report copied (also in Logs > more)')),
              );
            },
            child: const Text('Log an error + copy crash report'),
          ),
          OutlinedButton(
            onPressed: () async {
              final file = await Devtools.logger.saveReport();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(file == null ? 'Could not save' : 'Saved ${file.path}')),
              );
            },
            child: const Text('Save report to a file'),
          ),
          const _Section('Bloc / Riverpod helpers'),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: () {
                  // A real BlocObserver passes the Bloc instance here.
                  final bloc = CartBloc();
                  Devtools.logBlocEvent(bloc, const SettingsArgs(section: 'cart', verbose: true));
                  Devtools.logBlocTransition(
                    bloc,
                    event: 'AddItem',
                    currentState: {'items': 1},
                    nextState: {'items': 2},
                  );
                },
                child: const Text('bloc event + transition'),
              ),
              OutlinedButton(
                onPressed: () => Devtools.logRiverpodUpdate('counterProvider', 1, 2),
                child: const Text('riverpod update'),
              ),
            ],
          ),
          const Text('Filter the Logs tag by "bloc" or "riverpod". Types show as // Type hints.'),
          const _Section('Database (db_lens)'),
          const Text('Open the DB tool from the floating menu: Notes DB + App Prefs.'),
          const _Section('Router'),
          // 1. Plain Navigator.push with arguments.
          ElevatedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                settings: const RouteSettings(
                  name: '/profile',
                  arguments: <String, Object?>{
                    'userId': 42,
                    'name': 'Ann',
                    'roles': ['admin', 'qa'],
                  },
                ),
                builder: (_) => const RoutePage(),
              ),
            ),
            child: const Text('Navigator.push /profile + arguments'),
          ),
          // 2. A named route with a typed arguments object.
          ElevatedButton(
            onPressed: () => Navigator.of(context).pushNamed(
              '/settings',
              arguments: const SettingsArgs(section: 'privacy', verbose: true),
            ),
            child: const Text('pushNamed /settings + typed args'),
          ),
          // 3. A deep route with a query string, then push deeper from there.
          ElevatedButton(
            onPressed: () => Navigator.of(context).pushNamed(
              '/shop/phones/item/42?color=red&size=m',
              arguments: <String, Object?>{'level': 1},
            ),
            child: const Text('Deep route /shop/phones/item/42?color=red'),
          ),
          // Several levels in one go, so the stack has depth right away.
          OutlinedButton(
            onPressed: () {
              final nav = Navigator.of(context);
              for (var i = 1; i <= 3; i++) {
                nav.pushNamed('/shop/level-$i', arguments: <String, Object?>{'level': i});
              }
            },
            child: const Text('Push 3 levels'),
          ),
          const _Section('Xray (QA identifiers)'),
          const Text(
            'Tap the Xray icon to toggle ID badges, long-press it for the inventory. '
            'Enable "Show all widgets" to select any widget (Text too) for the generator.',
          ),
          // Has a Semantics identifier -> green SEM badge.
          Semantics(
            identifier: 'example_sem_button',
            child: FilledButton(onPressed: () {}, child: const Text('With Semantics id')),
          ),
          // Has a ValueKey -> blue KEY badge.
          FilledButton(
            key: const ValueKey<String>('example_key_button'),
            onPressed: () {},
            child: const Text('With ValueKey id'),
          ),
          // No identifier -> red MISSING badge.
          FilledButton(onPressed: () {}, child: const Text('Missing id')),
          const TextField(decoration: InputDecoration(labelText: 'Email (missing id)')),
          // Not an actionable widget, but a QA test asserts it: turn on
          // "Show all widgets" in Xray, tick it, Export selection, then
          // `dart run flutter_devtools_kit:xray_generate --selection <file>`.
          Semantics(identifier: 'home_text_order_total_42_00', child: Text('Order total: 42.00')),
          const SizedBox(height: 120),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );
}
