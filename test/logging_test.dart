import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_devtools_kit/src/logs/ui/logs_tab.dart';
import 'package:flutter_test/flutter_test.dart';

LogEntry entry(
  String message, {
  LogLevel level = LogLevel.info,
  String? tag,
  Object? error,
  StackTrace? stack,
  DateTime? time,
}) => LogEntry(
  id: 1,
  time: time ?? DateTime(2026, 1, 2, 3, 4, 5, 6),
  level: level,
  message: message,
  tag: tag,
  error: error,
  stackTrace: stack,
);

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

/// Lets real file IO finish inside a testWidgets body, then rebuilds.
Future<void> realIo(WidgetTester tester) async {
  // IO started inside the fake-async zone needs alternating real time (for the
  // platform) and microtask flushes (pump) to make progress.
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  setUp(() {
    Devtools.reset();
    dir = Directory.systemTemp.createTempSync('devtools_logs_');
  });
  tearDown(() {
    Devtools.reset();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  List<String> names(Directory d) =>
      d.listSync().map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last).toList()..sort();

  group('file logging', () {
    test('rotates by size and keeps at most maxFiles', () async {
      final w = LogFileWriter(
        resolveDirectory: () async => dir,
        maxFileSizeBytes: 300,
        maxFiles: 3,
        flushInterval: const Duration(hours: 1),
      );
      for (var i = 0; i < 40; i++) {
        w.write(entry('message number $i padded to make the line longer'));
      }
      await w.flush();
      expect(names(dir), ['devtools.1.log', 'devtools.2.log', 'devtools.log']);
      for (final f in dir.listSync().whereType<File>()) {
        expect(f.lengthSync(), lessThanOrEqualTo(300), reason: f.path);
      }
      // Newest lines live in the active file, the oldest were dropped.
      final active = File('${dir.path}/devtools.log').readAsStringSync();
      expect(active, contains('message number 39'));
      final all = names(dir).map((n) => File('${dir.path}/$n').readAsStringSync()).join();
      expect(all, isNot(contains('message number 0 ')));
      expect(w.isDisabled, isFalse);
      await w.dispose();
    });

    test('rotation order: .log is newest, .1 older, .2 oldest', () async {
      final w = LogFileWriter(
        resolveDirectory: () async => dir,
        maxFileSizeBytes: 100,
        maxFiles: 3,
        flushInterval: const Duration(hours: 1),
      );
      for (final m in ['aaaa', 'bbbb', 'cccc']) {
        w.write(entry('$m ${'.' * 40}')); // ~65 bytes: two never fit in 100
        await w.flush();
      }
      expect(File('${dir.path}/devtools.1.log').readAsStringSync(), contains('bbbb'));
      final newest = File('${dir.path}/devtools.log').readAsStringSync();
      final oldest = File('${dir.path}/devtools.2.log').readAsStringSync();
      expect(newest, contains('cccc'));
      expect(oldest, contains('aaaa'));
      await w.dispose();
    });

    test('maxFiles: 1 keeps only the active file', () async {
      final w = LogFileWriter(
        resolveDirectory: () async => dir,
        maxFileSizeBytes: 200,
        maxFiles: 1,
        flushInterval: const Duration(hours: 1),
      );
      for (var i = 0; i < 20; i++) {
        w.write(entry('line $i with some padding to fill the file up'));
      }
      await w.flush();
      expect(names(dir), ['devtools.log']);
      expect(File('${dir.path}/devtools.log').lengthSync(), lessThanOrEqualTo(200));
      await w.dispose();
    });

    test('an existing file is appended to and counted', () async {
      File('${dir.path}/devtools.log').writeAsStringSync('${'x' * 90}\n');
      final w = LogFileWriter(
        resolveDirectory: () async => dir,
        maxFileSizeBytes: 100,
        maxFiles: 2,
        flushInterval: const Duration(hours: 1),
      );
      w.write(entry('fresh'));
      await w.flush();
      expect(names(dir), ['devtools.1.log', 'devtools.log']);
      expect(File('${dir.path}/devtools.1.log').readAsStringSync(), startsWith('xxx'));
      expect(File('${dir.path}/devtools.log').readAsStringSync(), contains('fresh'));
      await w.dispose();
    });

    test('fileLogLevel filters what is written', () async {
      final w = LogFileWriter(
        resolveDirectory: () async => dir,
        minLevel: LogLevel.warning,
        flushInterval: const Duration(hours: 1),
      );
      w.write(entry('chatter', level: LogLevel.debug));
      w.write(entry('careful', level: LogLevel.warning));
      w.write(entry('broken', level: LogLevel.error));
      await w.flush();
      final text = File('${dir.path}/devtools.log').readAsStringSync();
      expect(text, isNot(contains('chatter')));
      expect(text, contains('careful'));
      expect(text, contains('broken'));
      await w.dispose();
    });

    test('an error entry flushes right away (no timer needed)', () async {
      final w = LogFileWriter(
        resolveDirectory: () async => dir,
        flushInterval: const Duration(hours: 1),
      );
      w.write(entry('fine'));
      expect(File('${dir.path}/devtools.log').existsSync(), isFalse, reason: 'batched');
      w.write(entry('crash', level: LogLevel.error));
      await settle();
      expect(File('${dir.path}/devtools.log').readAsStringSync(), contains('fine'));
      expect(File('${dir.path}/devtools.log').readAsStringSync(), contains('crash'));
      await w.dispose();
    });

    test('enableFileLog: false (default) writes nothing and creates nothing', () async {
      final sub = Directory('${dir.path}/nope');
      final logger = DevtoolsLogger(config: LogsConfig(logDirectory: sub));
      logger.add('hello', level: LogLevel.error);
      await logger.flushFiles();
      expect(sub.existsSync(), isFalse);
      expect(logger.fileLogActive, isFalse);
      expect(const LogsConfig().enableFileLog, isFalse);
    });

    test('the logger writes through to the files when enabled', () async {
      final logger = DevtoolsLogger()
        ..configure(LogsConfig(enableFileLog: true, logDirectory: dir, maxFiles: 2));
      addTearDown(() => logger.configure(const LogsConfig()));
      logger.add('persisted', tag: 'demo');
      logger.add('boom', level: LogLevel.error);
      await logger.flushFiles();
      final text = File('${dir.path}/devtools.log').readAsStringSync();
      expect(text, contains('[INFO] [demo] persisted'));
      expect(text, contains('[ERROR] boom'));
      expect((await logger.listLogFiles()).map((f) => f.uri.pathSegments.last), ['devtools.log']);

      // A repeated configure with the same file settings keeps the same writer.
      logger.configure(LogsConfig(enableFileLog: true, logDirectory: dir, maxFiles: 2));
      logger.add('after reconfigure');
      await logger.flushFiles();
      expect(File('${dir.path}/devtools.log').readAsStringSync(), contains('after reconfigure'));

      // Turning it off stops writing.
      logger.configure(const LogsConfig());
      logger.add('not persisted');
      await logger.flushFiles();
      expect(File('${dir.path}/devtools.log').readAsStringSync(), isNot(contains('not persisted')));
    });

    test('a write failure disables file logging, warns once, never throws', () async {
      final blocker = File('${dir.path}/blocker')..writeAsStringSync('i am a file');
      final logger = DevtoolsLogger()
        ..configure(
          LogsConfig(enableFileLog: true, logDirectory: Directory('${blocker.path}/sub')),
        );
      addTearDown(() => logger.configure(const LogsConfig()));
      expect(logger.fileLogActive, isTrue);
      logger.add('first');
      logger.add('second', level: LogLevel.error);
      await logger.flushFiles();
      await settle();
      expect(logger.fileLogFailed, isTrue);
      expect(logger.fileLogActive, isFalse);
      final warnings = logger.view.where((e) => e.message.startsWith('File logging stopped'));
      expect(warnings, hasLength(1));
      expect(warnings.single.level, LogLevel.warning);
      // Later writes are silently dropped.
      logger.add('third', level: LogLevel.error);
      await logger.flushFiles();
      await settle();
      expect(logger.view.where((e) => e.message.startsWith('File logging stopped')), hasLength(1));
      expect(logger.length, 4); // first, second, warning, third
    });

    test('a resolver that throws also degrades safely', () async {
      var failures = 0;
      final w = LogFileWriter(
        resolveDirectory: () async => throw StateError('no path_provider here'),
        flushInterval: const Duration(hours: 1),
        onFailure: (_) => failures++,
      );
      w.write(entry('x'));
      await w.flush();
      expect(w.isDisabled, isTrue);
      expect(failures, 1);
      w.write(entry('y', level: LogLevel.error));
      await w.flush();
      expect(failures, 1);
    });

    test('saved reports and log files are listed newest first; delete keeps reports', () async {
      final logger = DevtoolsLogger()
        ..configure(LogsConfig(enableFileLog: true, logDirectory: dir));
      addTearDown(() => logger.configure(const LogsConfig()));
      logger.add('hello', level: LogLevel.error);
      await logger.flushFiles();
      final report = await logger.saveReport();
      expect(report, isNotNull);
      expect(report!.readAsStringSync(), contains('hello'));
      final listed = (await logger.listLogFiles()).map((f) => f.uri.pathSegments.last).toList();
      expect(listed, hasLength(2));
      expect(listed.where((n) => n.startsWith('report_')), hasLength(1));
      await logger.deleteLogFiles();
      expect(names(dir).where((n) => n.startsWith('devtools')), isEmpty);
      expect(names(dir).where((n) => n.startsWith('report_')), hasLength(1));
    });
  });

  group('report', () {
    test('contains device info, the recent logs and the last network entries', () {
      final logger = DevtoolsLogger(
        config: const LogsConfig(extraReportInfo: {'App version': '1.2.3 (45)'}),
      );
      for (var i = 0; i < 5; i++) {
        logger.add('log line $i', tag: 't');
      }
      logger.error('it broke', error: StateError('bad'));
      final net = NetworkStore();
      final ok = net.begin(
        source: NetworkSource.dio,
        method: 'GET',
        uri: Uri.parse('https://api.test/a'),
      )!;
      net.complete(ok, statusCode: 200, body: '{}');
      final bad = net.begin(
        source: NetworkSource.dio,
        method: 'POST',
        uri: Uri.parse('https://api.test/b'),
      )!;
      net.complete(bad, statusCode: 500, body: 'oops');
      final dead = net.begin(
        source: NetworkSource.io,
        method: 'GET',
        uri: Uri.parse('https://api.test/c'),
      )!;
      net.fail(dead, 'timeout');
      logger.networkProvider = () => net.entries;

      final report = logger.buildReport(maxLogs: 4, maxNetwork: 2);
      expect(report, startsWith('=== Devtools report ==='));
      expect(report, contains('Platform:'));
      expect(report, contains('Build mode:'));
      expect(report, contains('App version: 1.2.3 (45)'));
      expect(report, contains('Logs (last 4, 1 errors)'));
      expect(report, isNot(contains('log line 0')), reason: 'only the last 4');
      expect(report, contains('log line 4'));
      expect(report, contains('it broke'));
      expect(report, contains('error: Bad state: bad'));
      expect(report, contains('Network (last 2)'));
      expect(report, isNot(contains('api.test/a')), reason: 'only the last 2');
      expect(report, contains('POST https://api.test/b -> 500'));
      expect(report, contains('GET https://api.test/c -> FAILED'));
      expect(report, contains('error: timeout'));
    });

    test('Devtools.buildReport uses the global stores', () {
      Devtools.log('global line', tag: 'g');
      final e = Devtools.network.begin(
        source: NetworkSource.io,
        method: 'GET',
        uri: Uri.parse('https://api.test/g'),
      )!;
      Devtools.network.complete(e, statusCode: 404);
      final r = Devtools.buildReport();
      expect(r, contains('global line'));
      expect(r, contains('GET https://api.test/g -> 404'));
    });

    test('empty report says (none)', () {
      final r = DevtoolsLogger().buildReport();
      expect(r, contains('(none)'));
    });
  });

  group('pretty console', () {
    test('plain format: time, padded level, tag, message', () {
      final text = LogConsoleFormatter.format(
        entry('hello', level: LogLevel.warning, tag: 'api'),
        ansi: false,
      );
      expect(text, '03:04:05.006 WARNING [api] hello');
      expect(text, isNot(contains('\x1B')));
      // Level names are padded to one width so messages line up.
      final a = LogConsoleFormatter.format(entry('x', level: LogLevel.info), ansi: false);
      final b = LogConsoleFormatter.format(entry('x', level: LogLevel.verbose), ansi: false);
      expect(a.indexOf('x'), b.indexOf('x'));
      expect(a, '03:04:05.006 INFO    x');
    });

    test('multi-line message, error and stack are indented under the message', () {
      final text = LogConsoleFormatter.format(
        entry(
          'line one\nline two',
          level: LogLevel.error,
          tag: 'bloc',
          error: StateError('nope'),
          stack: StackTrace.fromString('#0 main (file.dart:10)\n#1 run (file.dart:20)'),
        ),
        ansi: false,
      );
      final lines = text.split('\n');
      final col = lines.first.indexOf('line one');
      expect(col, 'hh:mm:ss.mmm ERROR   [bloc] '.length);
      expect(lines[1], '${' ' * col}line two');
      expect(lines[2], '${' ' * col}error: Bad state: nope');
      expect(lines[3], '${' ' * col}#0 main (file.dart:10)');
      expect(lines[4], '${' ' * col}#1 run (file.dart:20)');
    });

    test('ANSI: a color per level, bold level, reset after every span', () {
      final codes = <LogLevel, String>{
        LogLevel.verbose: '90',
        LogLevel.debug: '36',
        LogLevel.info: '32',
        LogLevel.warning: '33',
        LogLevel.error: '31',
      };
      for (final e in codes.entries) {
        final text = LogConsoleFormatter.format(entry('m', level: e.key), ansi: true);
        expect(text, contains('\x1B[1;${e.value}m'), reason: e.key.name);
        expect(text, contains('\x1B[0m'));
        // Stripping the escapes gives exactly the plain rendering.
        final stripped = text.replaceAll(RegExp('\x1B\\[[0-9;]*m'), '');
        expect(stripped, LogConsoleFormatter.format(entry('m', level: e.key), ansi: false));
      }
      // Errors and warnings also color the message itself.
      final err = LogConsoleFormatter.format(entry('boom', level: LogLevel.error), ansi: true);
      expect(err, contains('\x1B[31mboom\x1B[0m'));
      final info = LogConsoleFormatter.format(entry('fine'), ansi: true);
      expect(info, isNot(contains('\x1B[32mfine')));
    });

    test('falls back to plain text when ANSI is not supported', () {
      // Test runs have no terminal: auto-detect must say "no".
      expect(LogConsoleFormatter.detectAnsi(), isFalse);
    });

    test('prettyConsole prints app entries only, never when off', () {
      final printed = <String>[];
      final logger = DevtoolsLogger(
        config: const LogsConfig(prettyConsole: true, ansiColors: false),
      )..consoleSink = printed.add;
      logger.add('shown', level: LogLevel.warning, tag: 't');
      logger.add('captured', source: LogSource.console);
      logger.add('flutter error', source: LogSource.flutterError);
      expect(printed, hasLength(1));
      expect(printed.single, contains('WARNING [t] shown'));
      expect(printed.single, isNot(contains('\x1B')));

      final off = <String>[];
      final quiet = DevtoolsLogger()..consoleSink = off.add;
      quiet.add('nothing');
      expect(off, isEmpty);

      final colored = <String>[];
      final forced = DevtoolsLogger(config: const LogsConfig(prettyConsole: true, ansiColors: true))
        ..consoleSink = colored.add;
      forced.add('c');
      expect(colored.single, contains('\x1B['));
    });

    test('a throwing sink never breaks logging', () {
      final logger = DevtoolsLogger(
        config: const LogsConfig(prettyConsole: true, ansiColors: false),
      )..consoleSink = (_) => throw StateError('sink');
      expect(() => logger.add('x'), returnsNormally);
      expect(logger.length, 1);
    });
  });

  group('bloc / riverpod helpers', () {
    test('formatter: consistent text and truncation', () {
      expect(DevtoolsEventFormatter.blocEvent(_Bloc(), _Ev(3)), contains('_Bloc received _Ev'));
      expect(DevtoolsEventFormatter.blocEvent(_Bloc(), _Ev(3)), contains('"n": 3'));
      final t = DevtoolsEventFormatter.blocTransition(
        _Bloc(),
        event: _Ev(1),
        currentState: {'count': 1},
        nextState: {'count': 2},
      );
      expect(t, contains('transition on _Ev'));
      expect(t, contains('"count": 1'));
      expect(t, contains('"count": 2'));
      expect(DevtoolsEventFormatter.riverpodUpdate('counter', 1, 2), contains('counter updated'));
      expect(DevtoolsEventFormatter.providerName('named'), 'named');
      expect(DevtoolsEventFormatter.providerName(_Provider()), 'myProvider');
      expect(DevtoolsEventFormatter.providerName(_NoName()), '_NoName');
      expect(DevtoolsEventFormatter.payload('x' * 5000, maxLength: 20), contains('more chars'));
    });

    test('Devtools helpers log with the bloc / riverpod tag and the right level', () {
      final bloc = _Bloc();
      Devtools.logBlocEvent(bloc, _Ev(1));
      Devtools.logBlocTransition(bloc, event: _Ev(1), currentState: 0, nextState: 1);
      Devtools.logBlocChange(bloc, currentState: 1, nextState: 2);
      Devtools.logBlocError(bloc, StateError('bad'), StackTrace.current);
      Devtools.logRiverpodAdd(_Provider(), 0);
      Devtools.logRiverpodUpdate(_Provider(), 0, 1);
      Devtools.logRiverpodDispose(_Provider());
      Devtools.logRiverpodFail(_Provider(), StateError('x'));
      final e = Devtools.logger.entries;
      expect(e.map((x) => x.tag), [
        'bloc',
        'bloc',
        'bloc',
        'bloc',
        'riverpod',
        'riverpod',
        'riverpod',
        'riverpod', //
      ]);
      expect(e.map((x) => x.level), [
        LogLevel.debug,
        LogLevel.info,
        LogLevel.info,
        LogLevel.error,
        LogLevel.debug,
        LogLevel.info,
        LogLevel.verbose,
        LogLevel.error,
      ]);
      expect(e[3].stackTrace, isNotNull);
      expect(e[5].message, contains('myProvider updated'));
      expect(Devtools.logger.tags, ['bloc', 'riverpod']);
      expect(
        Devtools.logger.filter(const LogFilter(tag: 'riverpod')).length,
        4,
        reason: 'the tag filter works',
      );
    });
  });

  group('Logs page', () {
    Widget host(DevtoolsLogger logger, {DevtoolsShareHandler? onShare, Locale? locale}) =>
        MaterialApp(
          home: DevtoolsThemeScope(
            theme: DevtoolsTheme.dark,
            child: DevtoolsStringsScope(
              strings: DevtoolsStrings.forLocale(locale),
              child: Scaffold(
                body: LogsTab(
                  logger: logger,
                  consoleCapture: ValueNotifier<bool>(false),
                  onConsoleCaptureChanged: (_) {},
                  onShare: onShare,
                ),
              ),
            ),
          ),
        );

    List<String> mockClipboard(WidgetTester tester) {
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
      return copied;
    }

    Future<void> openMore(WidgetTester tester, String item) async {
      await tester.tap(find.byKey(const ValueKey<String>('devtools_logs_more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    testWidgets('the page shows device & app info, collapsed until asked', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final logger = DevtoolsLogger(
        config: const LogsConfig(
          extraReportInfo: <String, String>{'App version': '1.4.2 (87)', 'Flavor': 'staging'},
        ),
      );
      await tester.pumpWidget(host(logger));
      await tester.pump();

      final row = find.byKey(const ValueKey<String>('devtools_logs_build_info'));
      expect(row, findsOneWidget);
      expect(
        find.text('1.4.2 (87)'),
        findsNothing,
        reason: 'collapsed, so it does not push the logs down',
      );

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text('App version'), findsOneWidget);
      expect(find.text('1.4.2 (87)'), findsOneWidget);
      expect(find.text('staging'), findsOneWidget);
      expect(find.text('Build mode'), findsOneWidget, reason: 'detected facts show too');
    });

    testWidgets('without anything from the host it still shows what is detected', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(DevtoolsLogger()));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_logs_build_info')));
      await tester.pumpAndSettle();
      expect(find.text('Build mode'), findsOneWidget);
      expect(find.text('Platform'), findsOneWidget);
    });

    testWidgets('copying puts every line on the clipboard', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final copied = mockClipboard(tester);
      final logger = DevtoolsLogger(
        config: const LogsConfig(extraReportInfo: <String, String>{'Flavor': 'staging'}),
      );
      await tester.pumpWidget(host(logger));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_logs_build_info')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('devtools_logs_build_info_copy')));
      await tester.pumpAndSettle();
      expect(copied.single, contains('Flavor: staging'));
      expect(copied.single, contains('Build mode:'));
    });

    testWidgets('a message clipped by wrapping can still be opened', (tester) async {
      // 123 characters, no newlines: under every threshold the old heuristic
      // guessed with, yet it wraps past three lines on a phone and gets cut.
      const msg =
          'AsyncNotifierProvider<AppSession, AppSessionState>#83d29 -> '
          "AsyncData<AppSessionState>(value: Instance of 'AppSessionState')";
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final logger = DevtoolsLogger()..debug(msg);
      await tester.pumpWidget(host(logger));
      await tester.pump();

      final line = find.text(msg);
      final box = tester.renderObject<RenderBox>(line);
      final painter = TextPainter(
        text: TextSpan(text: msg, style: tester.widget<Text>(line).style),
        maxLines: 3,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: box.size.width);
      expect(painter.didExceedMaxLines, isTrue, reason: 'the fixture must actually be clipped');

      // The device info panel has a chevron too, so look inside this tile only.
      final tile = find.byKey(ValueKey<int>(logger.entries.single.id));
      expect(
        find.descendant(of: tile, matching: find.byIcon(Icons.expand_more)),
        findsOneWidget,
        reason: 'clipped text needs a visible way to open it',
      );
      await tester.tap(line);
      await tester.pump();
      expect(tester.widget<Text>(line).maxLines, isNull, reason: 'it should now show in full');
    });

    testWidgets('Share report uses onShare; without it, the report is copied', (tester) async {
      final logger = DevtoolsLogger()..add('visible in report', tag: 'x');
      final shared = <String>[];
      await tester.pumpWidget(host(logger, onShare: (text, {subject}) async => shared.add(text)));
      await openMore(tester, 'Share report');
      expect(shared.single, contains('visible in report'));
      expect(shared.single, startsWith('=== Devtools report'));

      final copied = mockClipboard(tester);
      await tester.pumpWidget(host(logger));
      await openMore(tester, 'Share report');
      expect(copied.single, contains('visible in report'));
      expect(find.text('Report copied'), findsOneWidget);
    });

    testWidgets('Copy report and Indonesian labels', (tester) async {
      final logger = DevtoolsLogger()..add('hello');
      final copied = mockClipboard(tester);
      await tester.pumpWidget(host(logger, locale: const Locale('id')));
      await openMore(tester, 'Salin laporan');
      expect(copied.single, contains('hello'));
    });

    testWidgets('Save report writes a file and shows where', (tester) async {
      final logger = DevtoolsLogger(config: LogsConfig(logDirectory: dir))..add('to disk');
      await tester.pumpWidget(host(logger));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_logs_more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save report'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await realIo(tester);
      expect(dir.listSync().whereType<File>().single.readAsStringSync(), contains('to disk'));
      expect(find.textContaining('Report saved'), findsOneWidget);
    });

    testWidgets('Log files lists files, shows the disabled hint, opens a file', (tester) async {
      File('${dir.path}/devtools.log').writeAsStringSync('2026 [INFO] stored line\n');
      final logger = DevtoolsLogger(config: LogsConfig(logDirectory: dir));
      await tester.pumpWidget(host(logger));
      await tester.tap(find.byKey(const ValueKey<String>('devtools_logs_more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log files'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await realIo(tester);
      expect(find.text('devtools.log'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('devtools_logfiles_disabled')), findsOneWidget);

      await tester.tap(find.text('devtools.log'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await realIo(tester);
      expect(find.textContaining('stored line'), findsOneWidget);
    });
  });

  group('device & app info', () {
    test('merges what the toolkit can detect with what the host supplied', () {
      final logger = DevtoolsLogger(
        config: const LogsConfig(
          extraReportInfo: <String, String>{'App version': '1.4.2 (87)', 'User': 'qa-12'},
        ),
      );
      final info = logger.buildInfo;
      expect(info['Build mode'], isNotNull, reason: 'detected by the toolkit');
      expect(info['Platform'], isNotNull);
      expect(info['App version'], '1.4.2 (87)', reason: 'only the host knows this');
      expect(info['User'], 'qa-12');
    });

    test('the host wins where both name the same thing', () {
      final logger = DevtoolsLogger(
        config: const LogsConfig(extraReportInfo: <String, String>{'Platform': 'kiosk'}),
      );
      expect(logger.buildInfo['Platform'], 'kiosk');
    });

    test('the report is built from the same map, so the two cannot drift', () {
      final logger = DevtoolsLogger(
        config: const LogsConfig(extraReportInfo: <String, String>{'Flavor': 'staging'}),
      );
      expect(logger.buildReport(), contains('Flavor: staging'));
      expect(logger.buildInfo['Flavor'], 'staging');
    });
  });
}

class _Ev {
  _Ev(this.n);
  final int n;
  Map<String, Object?> toJson() => {'n': n};
}

class _Bloc {}

class _Provider {
  final String name = 'myProvider';
}

class _NoName {}
