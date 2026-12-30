import 'dart:convert';

/// How an exported entry can be found again in source.
class XrayMatchStrategy {
  const XrayMatchStrategy._();

  /// Exact: the widget's creation location (file, line, column).
  static const String location = 'location';

  /// Fallback: screen + widget type + label (+ index). Skipped by the CLI when
  /// it is ambiguous.
  static const String screenTypeLabel = 'screen+type+label';
}

/// One widget the user picked on the device. Pure Dart: shared by the runtime
/// (export) and the CLI (import).
class XrayPick {
  const XrayPick({
    required this.id,
    required this.widgetType,
    required this.screen,
    this.label,
    this.file,
    this.line,
    this.column,
    this.index = 1,
  });

  /// Identifier to inject (the suggested id, or the existing one).
  final String id;
  final String widgetType;
  final String screen;
  final String? label;

  /// Creation location, when the build tracked it (debug + track-widget-creation).
  final String? file;
  final int? line;
  final int? column;

  /// 1-based position among widgets of the same type on the screen.
  final int index;

  bool get hasLocation => file != null && file!.isNotEmpty && line != null && column != null;

  String get matchStrategy =>
      hasLocation ? XrayMatchStrategy.location : XrayMatchStrategy.screenTypeLabel;

  /// Stable identity of "this widget in source": picking it twice (a rescan,
  /// or the same widget built in a list) is one entry.
  String get key =>
      hasLocation ? '$file:$line:$column' : '$screen|$widgetType|${label ?? ''}|$index';

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'widgetType': widgetType,
    'label': label,
    'screen': screen,
    'file': file,
    'line': line,
    'column': column,
    'index': index,
    'matchStrategy': matchStrategy,
  };

  static XrayPick? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final type = json['widgetType'];
    if (id is! String || id.trim().isEmpty || type is! String || type.trim().isEmpty) return null;
    String? str(Object? v) => v is String && v.isNotEmpty ? v : null;
    int? integer(Object? v) => v is int && v > 0 ? v : null;
    final screen = json['screen'];
    return XrayPick(
      id: id.trim(),
      widgetType: type.trim(),
      screen: screen is String ? screen : '',
      label: str(json['label']),
      file: str(json['file']),
      line: integer(json['line']),
      column: integer(json['column']),
      index: integer(json['index']) ?? 1,
    );
  }

  XrayPick withId(String newId) => XrayPick(
    id: newId,
    widgetType: widgetType,
    screen: screen,
    label: label,
    file: file,
    line: line,
    column: column,
    index: index,
  );
}

/// The exported selection document.
class XraySelectionDocument {
  XraySelectionDocument({required this.generatedAt, required List<XrayPick> entries})
    : entries = List<XrayPick>.unmodifiable(entries);

  static const int version = 1;

  final DateTime generatedAt;
  final List<XrayPick> entries;

  /// Builds the document from [picks]: duplicates (same [XrayPick.key]) are
  /// dropped and clashing ids get `_2`, `_3`, ... so every entry is unique.
  factory XraySelectionDocument.from(Iterable<XrayPick> picks, {required DateTime now}) {
    final seen = <String>{};
    final unique = <XrayPick>[
      for (final p in picks)
        if (seen.add(p.key)) p,
    ];
    final used = <String>{};
    final out = <XrayPick>[];
    for (final p in unique) {
      var id = p.id;
      var n = 1;
      while (!used.add(id)) {
        n++;
        id = '${p.id}_$n';
      }
      out.add(id == p.id ? p : p.withId(id));
    }
    return XraySelectionDocument(generatedAt: now, entries: out);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'version': version,
    'generatedAt': generatedAt.toUtc().toIso8601String(),
    'entries': <Object?>[for (final e in entries) e.toJson()],
  };

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Parses [text]. Throws [FormatException] with a readable message.
  static XraySelectionDocument parse(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (e) {
      throw FormatException('Not valid JSON (${e.message}).');
    }
    if (json is! Map) throw const FormatException('Expected a JSON object.');
    final v = json['version'];
    if (v is! int) throw const FormatException("Missing 'version'.");
    if (v > version) {
      throw FormatException('Selection version $v is newer than this tool supports ($version).');
    }
    final raw = json['entries'];
    if (raw is! List) throw const FormatException("Missing 'entries' list.");
    final entries = <XrayPick>[];
    for (var i = 0; i < raw.length; i++) {
      final e = XrayPick.fromJson(raw[i]);
      if (e == null) throw FormatException("Entry #${i + 1} needs 'id' and 'widgetType'.");
      entries.add(e);
    }
    final at = json['generatedAt'];
    return XraySelectionDocument(
      generatedAt:
          (at is String ? DateTime.tryParse(at) : null) ?? DateTime.fromMillisecondsSinceEpoch(0),
      entries: entries,
    );
  }
}
