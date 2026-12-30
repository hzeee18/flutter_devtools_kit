import 'xray_selection_matcher.dart';

/// How the generator injects identifiers.
enum XrayGenerationMode {
  /// Wrap with `Semantics(identifier: '...', child: ...)`.
  semantics,

  /// Add `key: const ValueKey('...')`.
  key,
}

/// A target widget call found in source.
class XrayParsedCall {
  const XrayParsedCall({
    required this.widgetType,
    required this.screen,
    required this.start,
    required this.end,
    required this.openParen,
    required this.closeParen,
    required this.line,
    required this.column,
    required this.hasExistingId,
    required this.skipForConst,
    required this.immediateConst,
    required this.enclosingConsts,
    this.label,
    this.locations = const <(int, int)>[],
    this.inParameterDefault = false,
  });

  /// (line, column) positions Flutter may report as this call's creation
  /// location: the type name, the constructor name after a `.`, a leading
  /// `const`.
  final List<(int, int)> locations;

  /// True when the call sits (through its outermost `const`) in a parameter
  /// default value, where wrapping it would break the declaration.
  final bool inParameterDefault;

  final String widgetType;
  final String screen;
  final int start;
  final int end;
  final int openParen;
  final int closeParen;
  final int line;
  final int column;
  final bool hasExistingId;

  /// True when the call sits in a `const` declaration that cannot be edited
  /// safely (e.g. `static const x = ...`).
  final bool skipForConst;
  final int? immediateConst;
  final List<int> enclosingConsts;
  final String? label;
}

class XrayPlannedEdit {
  const XrayPlannedEdit({
    required this.filePath,
    required this.line,
    required this.column,
    required this.widgetType,
    required this.generatedId,
    required this.mode,
    this.strippedConst = false,
  });

  final String filePath;
  final int line;
  final int column;
  final String widgetType;
  final String generatedId;
  final XrayGenerationMode mode;
  final bool strippedConst;
}

class XrayFileReport {
  const XrayFileReport({
    required this.filePath,
    required this.edits,
    required this.existingSkipped,
    required this.originalSource,
    required this.updatedSource,
  });

  final String filePath;
  final List<XrayPlannedEdit> edits;
  final int existingSkipped;
  final String originalSource;
  final String updatedSource;

  bool get wasModified => edits.isNotEmpty && originalSource != updatedSource;
}

class XraySummary {
  const XraySummary({
    required this.targetPath,
    required this.dryRun,
    required this.mode,
    required this.reports,
    this.selection,
  });

  /// Per-entry outcomes when run with `--selection`; null otherwise.
  final XraySelectionReport? selection;

  final String targetPath;
  final bool dryRun;
  final XrayGenerationMode mode;
  final List<XrayFileReport> reports;

  int get filesScanned => reports.length;
  int get filesModified => reports.where((r) => r.edits.isNotEmpty).length;
  int get generated => reports.fold(0, (s, r) => s + r.edits.length);
  int get skipped => reports.fold(0, (s, r) => s + r.existingSkipped);
}
