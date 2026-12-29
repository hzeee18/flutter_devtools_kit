import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(Devtools.reset);
  tearDown(Devtools.reset);

  group('DevtoolsLogger buffer', () {
    test('ring buffer keeps newest and tracks error count', () {
      final log = DevtoolsLogger(config: const LogsConfig(maxEntries: 3));
      log.error('e1');
      log.info('i1');
      log.info('i2');
      expect(log.errorCount, 1);
      log.info('i3'); // evicts e1
      expect(log.entries.map((e) => e.message), <String>['i1', 'i2', 'i3']);
      expect(log.errorCount, 0);
    });

    test('clear empties buffer and counters', () {
      final log = DevtoolsLogger()..error('x');
      log.clear();
      expect(log.length, 0);
      expect(log.errorCount, 0);
    });

    test('tags are distinct and sorted', () {
      final log = DevtoolsLogger()
        ..info('a', tag: 'net')
        ..info('b', tag: 'db')
        ..info('c', tag: 'net');
      expect(log.tags, <String>['db', 'net']);
    });

    test('exportText contains level, tag, message, error and stack', () {
      final log = DevtoolsLogger();
      log.error('boom', tag: 'api', error: 'bad', stackTrace: StackTrace.fromString('#0 main'));
      final text = log.exportText();
      expect(text, contains('[ERROR] [api] boom'));
      expect(text, contains('error: bad'));
      expect(text, contains('#0 main'));
    });
  });

  group('LogFilter (pure)', () {
    final entries = <LogEntry>[
      LogEntry(
        id: 1,
        time: DateTime(2026),
        level: LogLevel.debug,
        message: 'tick',
        tag: 'print',
        source: LogSource.console,
      ),
      LogEntry(
        id: 2,
        time: DateTime(2026),
        level: LogLevel.info,
        message: 'User logged in',
        tag: 'auth',
      ),
      LogEntry(
        id: 3,
        time: DateTime(2026),
        level: LogLevel.warning,
        message: 'Slow query 900ms',
        tag: 'db',
      ),
      LogEntry(
        id: 4,
        time: DateTime(2026),
        level: LogLevel.error,
        message: 'RenderFlex overflow',
        tag: 'flutter',
        source: LogSource.flutterError,
      ),
    ];
    List<int> ids(LogFilter f) => LogFilter.apply(entries, f).map((e) => e.id).toList();

    test('default filter keeps everything in order', () {
      expect(ids(const LogFilter()), <int>[1, 2, 3, 4]);
    });

    test('by min level', () {
      expect(ids(const LogFilter(minLevel: LogLevel.warning)), <int>[3, 4]);
    });

    test('by source', () {
      expect(ids(const LogFilter(sources: {LogSource.app})), <int>[2, 3]);
      expect(ids(const LogFilter(sources: {LogSource.console})), <int>[1]);
      expect(ids(const LogFilter(sources: {LogSource.flutterError})), <int>[4]);
      expect(ids(const LogFilter(sources: {})), isEmpty);
    });

    test('by tag and by text query (case-insensitive)', () {
      expect(ids(const LogFilter(tag: 'db')), <int>[3]);
      expect(ids(const LogFilter(query: 'LOGGED')), <int>[2]);
      expect(ids(const LogFilter(query: 'flutter')), <int>[4]); // matches tag
    });

    test('filters combine', () {
      expect(
        ids(const LogFilter(minLevel: LogLevel.info, sources: {LogSource.app}, query: 'query')),
        <int>[3],
      );
    });

    test('mute: substring, regex, invalid regex falls back to substring', () {
      expect(ids(const LogFilter(mutePatterns: ['tick'])), <int>[2, 3, 4]);
      expect(ids(const LogFilter(mutePatterns: [r'/\d+ms$/'])), <int>[1, 2, 4]);
      expect(ids(const LogFilter(mutePatterns: ['/(unclosed/'])), <int>[1, 2, 3, 4]);
      expect(ids(const LogFilter(mutePatterns: ['', '  '])), <int>[1, 2, 3, 4]);
      expect(LogFilter.isMuted('hello World', ['world']), isTrue);
    });

    test('logger applies its own mute patterns on top', () {
      final log = DevtoolsLogger(config: const LogsConfig(mutePatterns: ['noisy']))
        ..info('noisy heartbeat')
        ..info('real event');
      expect(log.filter(const LogFilter()).map((e) => e.message), <String>['real event']);
      log.removeMutePattern('noisy');
      expect(log.filter(const LogFilter()), hasLength(2));
      log.addMutePattern('real');
      expect(log.filter(const LogFilter()).map((e) => e.message), <String>['noisy heartbeat']);
    });
  });

  group('console capture', () {
    test('default config does NOT capture debugPrint', () {
      final original = debugPrint;
      Devtools.init(); // defaults
      expect(Devtools.consoleCapture.value, isFalse);
      expect(identical(debugPrint, original), isTrue, reason: 'debugPrint untouched');
      debugPrint('quiet');
      expect(Devtools.logger.length, 0);
    });

    test('explicit Devtools.log always records, even with capture off', () {
      Devtools.init();
      Devtools.log('explicit', tag: 'app', level: LogLevel.warning);
      final e = Devtools.logger.entries.single;
      expect(e.source, LogSource.app);
      expect(e.level, LogLevel.warning);
    });

    test('captureConsole: true records debugPrint as console source', () {
      Devtools.init(const DevtoolsConfig(logs: LogsConfig(captureConsole: true)));
      debugPrint('hello console');
      final e = Devtools.logger.entries.single;
      expect(e.message, 'hello console');
      expect(e.source, LogSource.console);
    });

    test('runtime toggle: on installs hooks, off restores originals', () {
      final originalPrint = debugPrint;
      final originalOnError = FlutterError.onError;
      Devtools.init();

      Devtools.setConsoleCapture(true);
      expect(Devtools.consoleCapture.value, isTrue);
      expect(identical(debugPrint, originalPrint), isFalse);
      debugPrint('captured');
      expect(Devtools.logger.length, 1);

      Devtools.setConsoleCapture(false);
      expect(Devtools.consoleCapture.value, isFalse);
      expect(identical(debugPrint, originalPrint), isTrue);
      expect(identical(FlutterError.onError, originalOnError), isTrue);
      debugPrint('not captured');
      expect(Devtools.logger.length, 1);
    });

    test('FlutterError is captured only while console capture is on', () {
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (_) {}; // keep the test runner quiet
      addTearDown(() => FlutterError.onError = originalOnError);
      Devtools.init();

      FlutterError.onError!(FlutterErrorDetails(exception: 'off-1'));
      expect(Devtools.logger.length, 0);

      Devtools.setConsoleCapture(true);
      FlutterError.onError!(FlutterErrorDetails(exception: 'on-1'));
      expect(Devtools.logger.length, 1);
      expect(Devtools.logger.entries.single.source, LogSource.flutterError);

      Devtools.setConsoleCapture(false);
      FlutterError.onError!(FlutterErrorDetails(exception: 'off-2'));
      expect(Devtools.logger.length, 1);
    });

    test('print via zoneSpecification obeys the toggle', () {
      Devtools.init();
      void run() {
        // ignore: avoid_print
        print('zoned');
      }

      final lines = <String>[];
      final spec = ZoneSpecification(
        print: (self, parent, zone, line) {
          Devtools.zoneSpecification.print!(self, parent, zone, line);
          lines.add(line);
        },
      );
      Zone.current.fork(specification: spec).run(run);
      expect(Devtools.logger.length, 0);
      Devtools.setConsoleCapture(true);
      Zone.current.fork(specification: spec).run(run);
      expect(Devtools.logger.length, 1);
    });
  });
}
