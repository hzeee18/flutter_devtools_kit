import 'dart:async';
import 'dart:io' show HttpClient;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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
      Devtools.init(const DevtoolsConfig(
        network: NetworkConfig(maxEntries: 300),
        logs: LogsConfig(
          captureConsole: false,
          mutePatterns: ['/heartbeat/'],
        ),
        // Theming: the default dark debugger theme is used. One real override:
        theme: DevtoolsTheme(accent: Color(0xFFFFB454)),
        // Or follow the host app, or go light:
        // theme: DevtoolsTheme.fromMaterialTheme(Theme.of(context)),  // needs a context
        // theme: DevtoolsTheme.light(),
        // Plug share_plus here if you want a native share sheet:
        // onShare: (text, {subject}) => Share.share(text, subject: subject),
      ));

      await _registerDatabases();

      runApp(
        FlutterDevtoolsKit(
          enabled: !kReleaseMode,
          allowInRelease: false,
          child: const ExampleApp(),
        ),
      );
    },
    (error, stack) => Devtools.log('Uncaught', level: LogLevel.error, error: error, stackTrace: stack),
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

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Devtools Kit Example',
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: const HomePage(),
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
          const _Section('Database (db_lens)'),
          const Text('Open the DB tool from the floating menu: Notes DB + App Prefs.'),
          const _Section('Xray (QA identifiers)'),
          const Text('Tap the Xray icon to toggle ID badges, long-press it for the inventory.'),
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
