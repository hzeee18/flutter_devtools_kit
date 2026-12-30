import '../core/xray_naming.dart';
import 'xray_cli_models.dart';
import 'xray_source_parser.dart';

/// Injects missing identifiers into Dart source, keeping `const` valid.
///
/// Idempotent: widgets that already have a `key:` or sit directly inside an
/// identified `Semantics` are skipped, so a second run changes nothing.
class XrayTransformer {
  const XrayTransformer._();

  static final RegExp _unsafe = RegExp(r'[^a-z0-9_]');

  static XrayFileReport transform({
    required String source,
    required String filePath,
    XrayGenerationMode mode = XrayGenerationMode.semantics,
    Set<String> customTargets = const <String>{},
    bool includeAll = false,
    String template = XrayNaming.defaultTemplate,
  }) {
    XrayFileReport unchanged(int skipped) => XrayFileReport(
      filePath: filePath,
      edits: const <XrayPlannedEdit>[],
      existingSkipped: skipped,
      originalSource: source,
      updatedSource: source,
    );

    final calls = XraySourceParser.parse(
      source: source,
      filePath: filePath,
      customTargets: customTargets,
      includeAll: includeAll,
    );
    final skipped = calls.where((c) => c.hasExistingId).length;
    final missing = calls.where((c) => !c.hasExistingId && !c.skipForConst).toList();
    if (missing.isEmpty) return unchanged(skipped);

    // Deterministic ids, unique within the file and against ids already there.
    final counters = <String, int>{};
    final candidates = <String>[];
    for (final c in missing) {
      final key = '${c.screen}_${c.widgetType}';
      final idx = (counters[key] ?? 0) + 1;
      counters[key] = idx;
      candidates.add(
        XrayNaming.buildId(
          screen: c.screen,
          widgetType: c.widgetType,
          label: c.label,
          index: idx,
          template: template,
        ),
      );
    }
    final reserved = XraySourceParser.existingIds(source);
    final ids = _avoid(XrayNaming.resolveCollisions(candidates), reserved);

    return _inject(
      source: source,
      filePath: filePath,
      mode: mode,
      missing: missing,
      ids: ids,
      skipped: skipped,
    );
  }

  /// Selection mode: injects exactly [calls] (already matched to picked
  /// widgets) with [baseIds], ignoring the widget catalog. Ids are kept unique
  /// within the file and against ids already in it.
  static XrayFileReport transformSelected({
    required String source,
    required String filePath,
    required List<XrayParsedCall> calls,
    required List<String> baseIds,
    XrayGenerationMode mode = XrayGenerationMode.semantics,
  }) {
    assert(calls.length == baseIds.length);
    if (calls.isEmpty) {
      return XrayFileReport(
        filePath: filePath,
        edits: const <XrayPlannedEdit>[],
        existingSkipped: 0,
        originalSource: source,
        updatedSource: source,
      );
    }
    final reserved = XraySourceParser.existingIds(source);
    final clean = <String>[
      for (final id in baseIds) id.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]+'), '_'),
    ];
    final ids = _avoid(XrayNaming.resolveCollisions(clean), reserved);
    return _inject(
      source: source,
      filePath: filePath,
      mode: mode,
      missing: calls,
      ids: ids,
      skipped: 0,
    );
  }

  static XrayFileReport _inject({
    required String source,
    required String filePath,
    required XrayGenerationMode mode,
    required List<XrayParsedCall> missing,
    required List<String> ids,
    required int skipped,
  }) {
    final edits = <XrayPlannedEdit>[];
    final patches = <_Patch>[];
    final strippedAt = <int>{};

    for (var i = 0; i < missing.length; i++) {
      final c = missing[i];
      final safe = ids[i].replaceAll(_unsafe, '');
      final id = safe.isEmpty ? 'widget_${i + 1}' : safe;
      var stripped = false;

      if (mode == XrayGenerationMode.semantics) {
        final constOffsets = <int>[
          if (c.immediateConst != null) c.immediateConst!,
          ...c.enclosingConsts,
        ];
        for (final off in constOffsets) {
          stripped = true;
          if (strippedAt.add(off)) {
            patches.add(_Patch(off, _constEnd(source, off), '', 10));
          }
        }
        patches.add(_Patch(c.start, c.start, "Semantics(identifier: '$id', child: ", 20));
        patches.add(_Patch(c.end, c.end, ')', 5));
      } else {
        final inConst = c.immediateConst != null || c.enclosingConsts.isNotEmpty;
        final expr = inConst ? "ValueKey('$id')" : "const ValueKey('$id')";
        final inner = source.substring(c.openParen + 1, c.closeParen).trim();
        patches.add(
          _Patch(
            c.openParen + 1,
            c.openParen + 1,
            inner.isEmpty ? 'key: $expr' : 'key: $expr, ',
            15,
          ),
        );
      }

      edits.add(
        XrayPlannedEdit(
          filePath: filePath,
          line: c.line,
          column: c.column,
          widgetType: c.widgetType,
          generatedId: id,
          mode: mode,
          strippedConst: stripped,
        ),
      );
    }

    // Apply back to front so earlier offsets stay valid.
    patches.sort((a, b) {
      final byStart = b.start.compareTo(a.start);
      return byStart != 0 ? byStart : a.priority.compareTo(b.priority);
    });
    var updated = source;
    for (final p in patches) {
      updated = updated.replaceRange(p.start, p.end, p.text);
    }

    return XrayFileReport(
      filePath: filePath,
      edits: edits,
      existingSkipped: skipped,
      originalSource: source,
      updatedSource: updated,
    );
  }

  static List<String> _avoid(List<String> ids, Set<String> reserved) {
    final taken = <String>{...reserved, ...ids};
    final out = <String>[];
    final used = <String>{};
    for (final id in ids) {
      var candidate = id;
      if (reserved.contains(candidate) || used.contains(candidate)) {
        var n = 1;
        while (taken.contains('${id}_$n') || used.contains('${id}_$n')) {
          n++;
        }
        candidate = '${id}_$n';
      }
      used.add(candidate);
      out.add(candidate);
    }
    return out;
  }

  static int _constEnd(String s, int offset) {
    var end = offset + 5;
    while (end < s.length && (s.codeUnitAt(end) == 32 || s.codeUnitAt(end) == 9)) {
      end++;
    }
    return end;
  }
}

class _Patch {
  const _Patch(this.start, this.end, this.text, this.priority);
  final int start;
  final int end;
  final String text;
  final int priority;
}
