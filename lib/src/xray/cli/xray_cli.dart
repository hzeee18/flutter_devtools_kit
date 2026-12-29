import 'dart:io';

import '../core/xray_naming.dart';
import 'xray_cli_models.dart';
import 'xray_file_scanner.dart';
import 'xray_transformer.dart';

/// Command line runner behind `dart run flutter_devtools_kit:xray_generate`.
class XrayCli {
  const XrayCli._();

  /// Returns the process exit code.
  static Future<int> run(List<String> args, {StringSink? out, StringSink? err}) async {
    final o = out ?? stdout;
    final e = err ?? stderr;
    final parsed = _parse(args);
    if (parsed.error != null) {
      e
        ..writeln('Error: ${parsed.error}')
        ..writeln();
      _usage(e);
      return 1;
    }
    if (parsed.help) {
      _usage(o);
      return 0;
    }
    final List<File> files;
    try {
      files = XrayFileScanner.scan(parsed.path);
    } on FileSystemException catch (ex) {
      e.writeln('Error: ${ex.message} (${parsed.path})');
      return 1;
    }
    final summary = generate(
      files: files,
      targetPath: parsed.path,
      dryRun: parsed.dryRun,
      mode: parsed.mode,
      customTargets: parsed.widgets,
      includeAll: parsed.allWidgets,
      template: parsed.template,
    );
    _report(o, summary);
    return 0;
  }

  /// Transforms [files]; writes them unless [dryRun].
  static XraySummary generate({
    required List<File> files,
    required String targetPath,
    bool dryRun = false,
    XrayGenerationMode mode = XrayGenerationMode.semantics,
    Set<String> customTargets = const <String>{},
    bool includeAll = false,
    String template = XrayNaming.defaultTemplate,
  }) {
    final reports = <XrayFileReport>[];
    for (final f in files) {
      final report = XrayTransformer.transform(
        source: f.readAsStringSync(),
        filePath: f.path,
        mode: mode,
        customTargets: customTargets,
        includeAll: includeAll,
        template: template,
      );
      if (!dryRun && report.wasModified) f.writeAsStringSync(report.updatedSource);
      reports.add(report);
    }
    return XraySummary(targetPath: targetPath, dryRun: dryRun, mode: mode, reports: reports);
  }

  static _Args _parse(List<String> args) {
    var path = 'lib';
    var dry = false;
    var help = false;
    var all = false;
    var mode = XrayGenerationMode.semantics;
    var template = XrayNaming.defaultTemplate;
    final widgets = <String>{};

    String? value(int i, String long) {
      final a = args[i];
      if (a.startsWith('$long=')) return a.substring(long.length + 1);
      return i + 1 < args.length ? args[i + 1] : null;
    }

    for (var i = 0; i < args.length; i++) {
      final a = args[i].trim();
      if (a.isEmpty) continue;
      bool takesValue(String long, [String? short]) =>
          a == long || a.startsWith('$long=') || (short != null && a == short);
      if (a == '--help' || a == '-h') {
        help = true;
      } else if (a == '--dry-run' || a == '-n') {
        dry = true;
      } else if (a == '--all-widgets' || a == '-a') {
        all = true;
      } else if (takesValue('--path', '-p')) {
        final v = value(i, '--path');
        if (v == null || v.isEmpty) return const _Args.error('Missing value for --path.');
        path = v;
        if (!a.contains('=')) i++;
      } else if (takesValue('--mode', '-m')) {
        final v = value(i, '--mode');
        if (v == 'semantics') {
          mode = XrayGenerationMode.semantics;
        } else if (v == 'key') {
          mode = XrayGenerationMode.key;
        } else {
          return _Args.error("Invalid --mode '$v' (use 'semantics' or 'key').");
        }
        if (!a.contains('=')) i++;
      } else if (takesValue('--widgets', '-w')) {
        final v = value(i, '--widgets');
        if (v == null || v.isEmpty) return const _Args.error('Missing value for --widgets.');
        widgets.addAll(v.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty));
        if (!a.contains('=')) i++;
      } else if (takesValue('--template', '-t')) {
        final v = value(i, '--template');
        if (v == null || v.isEmpty) return const _Args.error('Missing value for --template.');
        template = v;
        if (!a.contains('=')) i++;
      } else {
        return _Args.error("Unknown option '$a'.");
      }
    }
    return _Args(path, dry, help, all, mode, template, widgets);
  }

  static void _usage(StringSink s) => s
    ..writeln('Inject deterministic snake_case identifiers into Flutter widgets.')
    ..writeln()
    ..writeln('Usage: dart run flutter_devtools_kit:xray_generate [options]')
    ..writeln()
    ..writeln('  -p, --path <dir|file>   Target (default: lib)')
    ..writeln('  -m, --mode <mode>       semantics (default) | key')
    ..writeln('  -n, --dry-run           Print the plan, write nothing')
    ..writeln('  -w, --widgets <a,b>     Extra widget class names to target')
    ..writeln('  -a, --all-widgets       Target every non-layout widget')
    ..writeln('  -t, --template <tpl>    {screen}_{widget}_{label} (default)')
    ..writeln('  -h, --help              Show this help');

  static void _report(StringSink o, XraySummary s) {
    o.writeln(s.dryRun ? '[dry-run] No files were modified.' : 'Done.');
    for (final r in s.reports.where((r) => r.edits.isNotEmpty)) {
      o.writeln(r.filePath);
      for (final ed in r.edits) {
        o.writeln(
          '  ${ed.line}:${ed.column}  ${ed.widgetType}  ->  ${ed.generatedId}'
          '${ed.strippedConst ? '  (const removed)' : ''}',
        );
      }
    }
    o
      ..writeln('Files scanned: ${s.filesScanned}')
      ..writeln('Files ${s.dryRun ? 'to modify' : 'modified'}: ${s.filesModified}')
      ..writeln('Identifiers ${s.dryRun ? 'planned' : 'generated'}: ${s.generated}')
      ..writeln('Already identified (skipped): ${s.skipped}');
  }
}

class _Args {
  const _Args(
    this.path,
    this.dryRun,
    this.help,
    this.allWidgets,
    this.mode,
    this.template,
    this.widgets,
  ) : error = null;
  const _Args.error(this.error)
    : path = 'lib',
      dryRun = false,
      help = false,
      allWidgets = false,
      mode = XrayGenerationMode.semantics,
      template = XrayNaming.defaultTemplate,
      widgets = const <String>{};

  final String path;
  final bool dryRun;
  final bool help;
  final bool allWidgets;
  final XrayGenerationMode mode;
  final String template;
  final Set<String> widgets;
  final String? error;
}
