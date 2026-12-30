import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import '../network/network_entry.dart';
import 'log_entry.dart';

/// Builds the shareable crash / bug report text. [build] is pure.
class LogReport {
  const LogReport._();

  /// Basic facts about the device and build. No new dependency: app version
  /// is only included when the host passes it through
  /// `LogsConfig.extraReportInfo`.
  static Map<String, String> deviceInfo() {
    final info = <String, String>{
      'Build mode': kReleaseMode
          ? 'release'
          : kProfileMode
          ? 'profile'
          : 'debug',
      'Platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
    };
    try {
      if (!kIsWeb) {
        info['OS version'] = Platform.operatingSystemVersion;
        info['Dart'] = Platform.version.split(' ').first;
      }
      info['Locale'] = PlatformDispatcher.instance.locale.toLanguageTag();
    } catch (_) {
      // Best effort only.
    }
    return info;
  }

  /// One-line summary of a request: `GET https://x/y -> 500 (120 ms)`.
  static String networkLine(NetworkEntry e) {
    final status = e.hasFailed
        ? 'FAILED'
        : (e.statusCode?.toString() ?? (e.isPending ? 'pending' : '-'));
    final ms = e.duration?.inMilliseconds;
    final b = StringBuffer('${e.method} ${e.uri} -> $status');
    if (ms != null) b.write(' ($ms ms)');
    if (e.isSimulated) b.write('  [SIMULATED]');
    if (e.error != null) b.write('  error: ${e.error}');
    return b.toString();
  }

  /// The report: header, device / app info, the latest [maxLogs] log entries
  /// and the latest [maxNetwork] requests (both oldest first).
  static String build({
    required DateTime now,
    required Map<String, String> info,
    required Iterable<LogEntry> logs,
    Iterable<NetworkEntry> network = const <NetworkEntry>[],
    int maxLogs = 200,
    int maxNetwork = 20,
  }) {
    final logList = logs.toList();
    final logTail = logList.length > maxLogs ? logList.sublist(logList.length - maxLogs) : logList;
    final netList = network.toList();
    final netTail = netList.length > maxNetwork
        ? netList.sublist(netList.length - maxNetwork)
        : netList;
    final errors = logTail.where((e) => e.level == LogLevel.error).length;

    final b = StringBuffer()
      ..writeln('=== Devtools report ===')
      ..writeln('Generated: ${now.toIso8601String()}')
      ..writeln()
      ..writeln('--- Device / app ---');
    for (final e in info.entries) {
      b.writeln('${e.key}: ${e.value}');
    }
    b
      ..writeln()
      ..writeln('--- Logs (last ${logTail.length}, $errors errors) ---');
    if (logTail.isEmpty) b.writeln('(none)');
    for (final l in logTail) {
      b.writeln(l.toText());
    }
    b
      ..writeln()
      ..writeln('--- Network (last ${netTail.length}) ---');
    if (netTail.isEmpty) b.writeln('(none)');
    for (final n in netTail) {
      b.writeln(networkLine(n));
    }
    return b.toString().trimRight();
  }
}
