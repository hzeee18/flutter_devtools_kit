import '../core/xray_catalog.dart';
import '../core/xray_selection.dart';
import 'xray_cli_models.dart';
import 'xray_source_parser.dart';
import 'xray_transformer.dart';

/// A Dart file offered to the matcher.
class XraySourceFile {
  const XraySourceFile({required this.path, required this.absolutePath, required this.source});

  /// As printed in reports.
  final String path;

  /// Absolute, `/`-separated; compared with the creation location.
  final String absolutePath;
  final String source;
}

enum XrayMatchStatus { injected, alreadyIdentified, notFound, ambiguous, skippedUnsafe }

/// What happened to one selection entry.
class XrayEntryOutcome {
  const XrayEntryOutcome({
    required this.entry,
    required this.status,
    required this.reason,
    this.filePath,
    this.line,
    this.column,
    this.generatedId,
    this.viaLocation = false,
  });

  final XrayPick entry;
  final XrayMatchStatus status;
  final String reason;
  final String? filePath;
  final int? line;
  final int? column;

  /// The id written (injected only).
  final String? generatedId;

  /// True when the creation location found the widget, false when the
  /// screen / type / label fallback did.
  final bool viaLocation;
}

/// Result of applying a selection to a set of files.
class XraySelectionReport {
  XraySelectionReport({required this.outcomes, required this.fileReports});

  final List<XrayEntryOutcome> outcomes;
  final List<XrayFileReport> fileReports;

  int count(XrayMatchStatus s) => outcomes.where((o) => o.status == s).length;
  int get injected => count(XrayMatchStatus.injected);
  int get alreadyIdentified => count(XrayMatchStatus.alreadyIdentified);
  int get notFound => count(XrayMatchStatus.notFound);
  int get ambiguous => count(XrayMatchStatus.ambiguous);
  int get skippedUnsafe => count(XrayMatchStatus.skippedUnsafe);
}

/// Finds each picked widget in source and injects identifiers for exactly
/// those, never for anything else. Pure Dart.
class XraySelectionMatcher {
  const XraySelectionMatcher._();

  static XraySelectionReport apply({
    required List<XraySourceFile> files,
    required List<XrayPick> entries,
    XrayGenerationMode mode = XrayGenerationMode.semantics,
  }) {
    final types = <String>{for (final e in entries) XrayCatalog.normalize(e.widgetType)};
    final parsed = <XraySourceFile, List<XrayParsedCall>>{
      for (final f in files)
        f: XraySourceParser.parse(source: f.source, filePath: f.path, onlyTypes: types),
    };
    final allIds = <String>{for (final f in files) ...XraySourceParser.existingIds(f.source)};

    final outcomes = <XrayEntryOutcome>[];
    final plannedByFile = <XraySourceFile, List<(XrayPick, XrayParsedCall, bool)>>{};
    final claimed = <XrayParsedCall, XrayPick>{};

    for (final entry in entries) {
      final type = XrayCatalog.normalize(entry.widgetType);
      XraySourceFile? file;
      XrayParsedCall? call;
      var viaLocation = false;
      String? note;

      // 1. Exact: the creation location.
      List<XraySourceFile> searchIn = files;
      if (entry.hasLocation) {
        final resolved = resolveFile(entry.file!, files);
        if (resolved != null) {
          searchIn = <XraySourceFile>[resolved];
          final hits = <XrayParsedCall>[
            for (final c in parsed[resolved]!)
              if (c.widgetType == type && c.locations.contains((entry.line!, entry.column!))) c,
          ];
          if (hits.length == 1) {
            file = resolved;
            call = hits.single;
            viaLocation = true;
          } else if (hits.length > 1) {
            outcomes.add(
              _out(entry, XrayMatchStatus.ambiguous, 'several $type calls at the location'),
            );
            continue;
          } else {
            note = 'location ${entry.line}:${entry.column} no longer matches';
          }
        } else {
          note = 'file ${entry.file} is not in the scanned path';
        }
      }

      // 2. Fallback: screen + type + label, only when unique.
      if (call == null) {
        if (allIds.contains(entry.id)) {
          outcomes.add(
            _out(entry, XrayMatchStatus.alreadyIdentified, "id '${entry.id}' is already in source"),
          );
          continue;
        }
        final cands = <(XraySourceFile, XrayParsedCall)>[
          for (final f in searchIn)
            for (final c in parsed[f]!)
              if (c.widgetType == type && labelMatches(c.label, entry.label)) (f, c),
        ];
        var pool = cands;
        if (entry.screen.isNotEmpty) {
          final onScreen = cands.where((x) => x.$2.screen == entry.screen).toList();
          if (onScreen.isNotEmpty) pool = onScreen;
        }
        if (pool.isEmpty) {
          final dynamicLabel = entry.label != null;
          // No location and a label to match: in an app that translates its
          // labels the text never appears as a literal, so this fallback cannot
          // succeed however the source is written. Say that, rather than
          // letting it read as "the widget is missing".
          final runtimeLabel = dynamicLabel && !entry.hasLocation;
          outcomes.add(
            _out(
              entry,
              XrayMatchStatus.notFound,
              '${note == null ? '' : '$note; '}no $type'
              '${dynamicLabel ? " with label '${entry.label}' (as a string literal)" : ''}'
              ' found in source'
              '${runtimeLabel ? '. The label may be built at runtime (i18n, string'
                        ' interpolation), and then it is never a literal: pick a widget your'
                        ' own project created, or re-export from a debug build with'
                        ' --track-widget-creation so the exact location travels with it' : ''}',
            ),
          );
          continue;
        }
        if (pool.length > 1) {
          final open = pool.where((x) => !x.$2.hasExistingId).length;
          if (open == 0) {
            outcomes.add(
              _out(
                entry,
                XrayMatchStatus.alreadyIdentified,
                'all ${pool.length} matches already have an id',
              ),
            );
          } else {
            outcomes.add(
              _out(
                entry,
                XrayMatchStatus.ambiguous,
                '${pool.length} candidates match by screen/type/label'
                ' (${pool.take(3).map((x) => '${x.$1.path}:${x.$2.line}').join(', ')}'
                '${pool.length > 3 ? ', ...' : ''}); re-export on a debug build for exact locations',
              ),
            );
          }
          continue;
        }
        file = pool.single.$1;
        call = pool.single.$2;
      }

      final f = file!;
      final c = call;
      final prior = claimed[c];
      if (prior != null) {
        outcomes.add(
          outcome(
            entry,
            XrayMatchStatus.alreadyIdentified,
            "same widget as '${prior.id}'",
            file: f,
            call: c,
            viaLocation: viaLocation,
          ),
        );
        continue;
      }
      claimed[c] = entry;
      if (c.hasExistingId) {
        outcomes.add(
          outcome(
            entry,
            XrayMatchStatus.alreadyIdentified,
            'already has a key or Semantics identifier',
            file: f,
            call: c,
            viaLocation: viaLocation,
          ),
        );
        continue;
      }
      if (c.skipForConst) {
        outcomes.add(
          outcome(
            entry,
            XrayMatchStatus.skippedUnsafe,
            'inside a const declaration',
            file: f,
            call: c,
            viaLocation: viaLocation,
          ),
        );
        continue;
      }
      if (mode == XrayGenerationMode.semantics && c.inParameterDefault) {
        outcomes.add(
          outcome(
            entry,
            XrayMatchStatus.skippedUnsafe,
            'parameter default value (wrapping would break const); use --mode key',
            file: f,
            call: c,
            viaLocation: viaLocation,
          ),
        );
        continue;
      }
      (plannedByFile[f] ??= <(XrayPick, XrayParsedCall, bool)>[]).add((entry, c, viaLocation));
    }

    final reports = <XrayFileReport>[];
    for (final f in files) {
      final planned = plannedByFile[f];
      if (planned == null) continue;
      planned.sort((a, b) => a.$2.start.compareTo(b.$2.start));
      final report = XrayTransformer.transformSelected(
        source: f.source,
        filePath: f.path,
        calls: [for (final p in planned) p.$2],
        baseIds: [for (final p in planned) p.$1.id],
        mode: mode,
      );
      reports.add(report);
      for (var i = 0; i < planned.length; i++) {
        outcomes.add(
          outcome(
            planned[i].$1,
            XrayMatchStatus.injected,
            planned[i].$3 ? 'matched by creation location' : 'matched by screen/type/label',
            file: f,
            call: planned[i].$2,
            id: report.edits[i].generatedId,
            viaLocation: planned[i].$3,
          ),
        );
      }
    }

    // Report in selection order.
    final order = <XrayPick, int>{for (var i = 0; i < entries.length; i++) entries[i]: i};
    outcomes.sort((a, b) => order[a.entry]!.compareTo(order[b.entry]!));
    return XraySelectionReport(outcomes: outcomes, fileReports: reports);
  }

  static XrayEntryOutcome _out(
    XrayPick entry,
    XrayMatchStatus status,
    String reason, [
    XraySourceFile? file,
    XrayParsedCall? call,
  ]) => outcome(entry, status, reason, file: file, call: call);

  static XrayEntryOutcome outcome(
    XrayPick entry,
    XrayMatchStatus status,
    String reason, {
    XraySourceFile? file,
    XrayParsedCall? call,
    String? id,
    bool viaLocation = false,
  }) => XrayEntryOutcome(
    entry: entry,
    status: status,
    reason: reason,
    filePath: file?.path,
    line: call?.line,
    column: call?.column,
    generatedId: id,
    viaLocation: viaLocation,
  );

  /// Maps a creation-location file (`file:///abs/x.dart`, `package:app/x.dart`
  /// or a plain path) to one of [files]: the same absolute path, else the one
  /// sharing the longest unique path suffix (at least two segments), so an
  /// export made on another checkout still resolves.
  static XraySourceFile? resolveFile(String location, List<XraySourceFile> files) {
    var raw = location.replaceAll(r'\', '/');
    if (raw.startsWith('file://')) {
      try {
        raw = Uri.parse(location).toFilePath(windows: false);
      } catch (_) {
        raw = raw.substring(7);
      }
    } else if (raw.startsWith('package:')) {
      final slash = raw.indexOf('/');
      raw = slash == -1 ? raw : 'lib/${raw.substring(slash + 1)}';
    }
    for (final f in files) {
      if (f.absolutePath == raw) return f;
    }
    final want = raw.split('/').where((s) => s.isNotEmpty).toList();
    var best = 0;
    final winners = <XraySourceFile>[];
    for (final f in files) {
      final have = f.absolutePath.split('/').where((s) => s.isNotEmpty).toList();
      var n = 0;
      while (n < want.length &&
          n < have.length &&
          want[want.length - 1 - n] == have[have.length - 1 - n]) {
        n++;
      }
      if (n > best) {
        best = n;
        winners
          ..clear()
          ..add(f);
      } else if (n == best && n > 0) {
        winners.add(f);
      }
    }
    return best >= 2 && winners.length == 1 ? winners.single : null;
  }

  static final RegExp _interpolation = RegExp(r'\$\{[^}]*\}|\$[A-Za-z_][A-Za-z0-9_]*');

  /// Source label vs. runtime label: equal, or the source literal has `$x`
  /// interpolations that the runtime text fills in.
  static bool labelMatches(String? source, String? runtime) {
    if (source == null || runtime == null) return source == runtime;
    final a = source.trim();
    final b = runtime.trim();
    if (a == b) return true;
    if (!a.contains(r'$')) return false;
    final buf = StringBuffer('^');
    var last = 0;
    for (final m in _interpolation.allMatches(a)) {
      buf
        ..write(RegExp.escape(a.substring(last, m.start)))
        ..write('.*');
      last = m.end;
    }
    buf
      ..write(RegExp.escape(a.substring(last)))
      ..write(r'$');
    return RegExp(buf.toString(), dotAll: true).hasMatch(b);
  }
}
