import 'dart:collection';
import 'dart:convert';

/// How a value was turned into text.
enum ValueKind {
  /// null, number, bool or string.
  primitive,

  /// A Map / Iterable (pretty JSON).
  structured,

  /// An object that exposes `toJson()` / `toMap()` (pretty JSON of the result).
  json,

  /// An enum (its name).
  enumValue,

  /// Fallback: the object's own `toString()`.
  text,

  /// Fallback, but `toString()` is the useless default (`Instance of 'Foo'`).
  opaque,
}

/// One line of a formatted value plus the type of what it shows, so the UI can
/// render `value   // Type`. [type] is `null` for closing brackets and markers.
class TypedLine {
  const TypedLine(this.text, [this.type]);
  final String text;
  final String? type;

  @override
  String toString() => type == null ? text : '$text // $type';
}

/// Result of [DevtoolsValueFormatter.format].
class FormattedValue {
  const FormattedValue({
    required this.text,
    required this.kind,
    this.typeName,
    this.typeLabel,
    this.lines = const <TypedLine>[],
    this.opaqueTypes = const <String>[],
    this.truncated = false,
  });

  /// Display text (pretty JSON for structured values). This is what copy
  /// actions use: the real value, no type comments.
  final String text;
  final ValueKind kind;

  /// Runtime type of a non-trivial value (models, enums); `null` for plain
  /// primitives, maps and lists.
  final String? typeName;

  /// Clean type label of the whole value (`int`, `List<String>`, `User`,
  /// `OrderStatus (enum)`, `null`).
  final String? typeLabel;

  /// [text] split into lines, each with the type of the value on it. Joined
  /// with `\n` the line texts equal [text].
  final List<TypedLine> lines;

  /// Types somewhere inside the value that only have the default
  /// `Instance of '...'` `toString()` (their fields cannot be shown).
  final List<String> opaqueTypes;

  /// The value was cut: too deep, too many items or too long.
  final bool truncated;

  bool get hasOpaque => opaqueTypes.isNotEmpty;

  @override
  String toString() => text;
}

/// Turns any Dart value into readable text. Pure; never throws.
///
/// Resolution order for a value:
/// 1. `null`, `num`, `bool`, `String`: as is.
/// 2. `Map` / `Iterable`: recursed into, pretty JSON.
/// 3. an object with `toJson()` (then `toMap()`), found dynamically:
///    the result is recursed into, pretty JSON.
/// 4. an `Enum`: its name.
/// 5. fallback: `toString()` (freezed / Equatable / json_serializable models
///    have a useful one), with the runtime type reported next to it.
/// 6. when `toString()` is the useless `Instance of 'Foo'`, the value is
///    flagged ([FormattedValue.opaqueTypes]) so the UI can explain it.
///
/// Cycles, very deep and very large structures are cut with a marker. Every
/// line carries the type of its value ([TypedLine.type]).
class DevtoolsValueFormatter {
  const DevtoolsValueFormatter._();

  static const int defaultMaxDepth = 8;
  static const int defaultMaxItems = 200;
  static const int defaultMaxLength = 20000;
  static const int _maxNodes = 5000;

  static final RegExp _defaultToString = RegExp(r"^Instance of '.*'$");
  static const JsonEncoder _compact = JsonEncoder();

  /// Formats [value]. With [pretty] false, structures are one-liners.
  static FormattedValue format(
    Object? value, {
    bool pretty = true,
    int maxDepth = defaultMaxDepth,
    int maxItems = defaultMaxItems,
    int maxLength = defaultMaxLength,
  }) {
    try {
      final ctx = _Ctx(maxDepth: maxDepth, maxItems: maxItems);
      final root = ctx.resolve(value, 0);
      final kind = ctx.topKind ?? ValueKind.primitive;
      final label = typeLabel(value);

      var lines = <TypedLine>[];
      String text;
      if (root.isContainer) {
        if (pretty) {
          lines = _linesOf(root);
          text = lines.map((l) => l.text).join('\n');
        } else {
          text = _compact.convert(root.toJson());
        }
      } else {
        final json = root.json;
        // A top-level string is shown raw; a JSON-looking one is pretty-printed.
        text = json is String ? (pretty ? _prettyJsonString(json) : json) : _compact.convert(json);
        lines = text.split('\n').asMap().entries.map((e) {
          return TypedLine(e.value, e.key == 0 ? label : null);
        }).toList();
      }

      var truncated = ctx.truncated;
      if (text.length > maxLength) {
        final more = text.length - maxLength;
        text = '${text.substring(0, maxLength)}... ($more more chars)';
        lines = _cutLines(lines, maxLength, '... ($more more chars)');
        truncated = true;
      }
      return FormattedValue(
        text: text,
        kind: kind,
        typeName: _typeNameFor(value, kind),
        typeLabel: label,
        lines: lines,
        opaqueTypes: ctx.opaque,
        truncated: truncated,
      );
    } catch (_) {
      final type = _safeType(value);
      return FormattedValue(
        text: '<unprintable $type>',
        kind: ValueKind.opaque,
        typeName: type,
        typeLabel: type,
        lines: <TypedLine>[TypedLine('<unprintable $type>', type)],
      );
    }
  }

  /// Single-line text of [value] (compact JSON for structures).
  static String inline(Object? value, {int maxLength = 500}) {
    final t = format(value, pretty: false, maxLength: maxLength).text;
    return t.replaceAll(RegExp(r'\s*\n\s*'), ' ');
  }

  /// Clean public type name of [value], as shown in `// Type` hints:
  /// `int`, `String`, `bool`, `null`, `List<String>`, `Map<String, dynamic>`,
  /// `Set<int>`, `User`, `OrderStatus (enum)`. VM internals such as `_Map`,
  /// `_GrowableList` or `_InternalLinkedHashMap` are mapped to the public name.
  static String typeLabel(Object? value) {
    if (value == null) return 'null';
    if (value is bool) return 'bool';
    if (value is int) return 'int';
    if (value is double) return 'double';
    if (value is String) return 'String';
    final raw = _safeType(value);
    if (value is Enum) return '$raw (enum)';
    final generics = _genericArgs(raw);
    if (value is Map) return 'Map$generics';
    if (value is List) return 'List$generics';
    if (value is Set) return 'Set$generics';
    if (value is Iterable) {
      final args = _splitArgs(generics);
      return args.isEmpty ? 'Iterable' : 'Iterable<${args.last}>';
    }
    return raw;
  }

  /// `<String, dynamic>` part of `_Map<String, dynamic>`, or `''`.
  static String _genericArgs(String raw) {
    final i = raw.indexOf('<');
    return i < 0 ? '' : raw.substring(i);
  }

  /// Top-level comma separated arguments of `<A, Map<B, C>>`.
  static List<String> _splitArgs(String generics) {
    if (generics.length < 3 || !generics.startsWith('<') || !generics.endsWith('>')) {
      return const <String>[];
    }
    final inner = generics.substring(1, generics.length - 1);
    final out = <String>[];
    var depth = 0;
    var start = 0;
    for (var i = 0; i < inner.length; i++) {
      final c = inner[i];
      if (c == '<' || c == '(') depth++;
      if (c == '>' || c == ')') depth--;
      if (c == ',' && depth == 0) {
        out.add(inner.substring(start, i).trim());
        start = i + 1;
      }
    }
    out.add(inner.substring(start).trim());
    return out;
  }

  static List<TypedLine> _cutLines(List<TypedLine> lines, int maxLength, String marker) {
    final out = <TypedLine>[];
    var used = 0;
    for (final l in lines) {
      if (used + l.text.length > maxLength) break;
      out.add(l);
      used += l.text.length + 1;
    }
    out.add(TypedLine(marker));
    return out;
  }

  static String? _typeNameFor(Object? value, ValueKind kind) {
    switch (kind) {
      case ValueKind.primitive:
      case ValueKind.structured:
        return null;
      case ValueKind.json:
      case ValueKind.enumValue:
      case ValueKind.text:
      case ValueKind.opaque:
        return _safeType(value);
    }
  }

  static String _safeType(Object? v) {
    try {
      return v.runtimeType.toString();
    } catch (_) {
      return 'Object';
    }
  }

  /// A String holding a JSON object / array is pretty-printed.
  static String _prettyJsonString(String s) {
    final t = s.trim();
    if (t.isEmpty || !(t.startsWith('{') || t.startsWith('['))) return s;
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(t));
    } catch (_) {
      return s;
    }
  }

  /// Whether [text] is the default `Object.toString()`.
  static bool isDefaultToString(String text) => _defaultToString.hasMatch(text);

  // --- Pretty JSON lines, each tagged with its type ------------------------

  static List<TypedLine> _linesOf(_Node root) {
    final out = <TypedLine>[];
    _emit(root, '', 0, false, out);
    return out;
  }

  static void _emit(_Node n, String keyPrefix, int indent, bool comma, List<TypedLine> out) {
    final pad = '  ' * indent;
    final tail = comma ? ',' : '';
    if (!n.isContainer) {
      out.add(TypedLine('$pad$keyPrefix${jsonEncode(n.json)}$tail', n.type));
      return;
    }
    final open = n.isMap ? '{' : '[';
    final close = n.isMap ? '}' : ']';
    if (n.children.isEmpty) {
      out.add(TypedLine('$pad$keyPrefix$open$close$tail', n.type));
      return;
    }
    out.add(TypedLine('$pad$keyPrefix$open', n.type));
    for (var i = 0; i < n.children.length; i++) {
      final c = n.children[i];
      final k = n.isMap ? '${jsonEncode(c.key)}: ' : '';
      _emit(c.node, k, indent + 1, i < n.children.length - 1, out);
    }
    out.add(TypedLine('$pad$close$tail'));
  }
}

/// A resolved (JSON-able) value with the type of what it came from.
class _Node {
  _Node.scalar(this.json, this.type) : isMap = false, isContainer = false, children = const [];
  _Node.map(this.children, this.type) : json = null, isMap = true, isContainer = true;
  _Node.list(this.children, this.type) : json = null, isMap = false, isContainer = true;

  /// Scalar value (null / bool / num / String).
  final Object? json;
  final String? type;
  final bool isMap;
  final bool isContainer;
  final List<_Child> children;

  Object? toJson() {
    if (!isContainer) return json;
    if (isMap) return <String, Object?>{for (final c in children) c.key: c.node.toJson()};
    return <Object?>[for (final c in children) c.node.toJson()];
  }
}

class _Child {
  const _Child(this.key, this.node);
  final String key;
  final _Node node;
}

class _Ctx {
  _Ctx({required this.maxDepth, required this.maxItems});

  final int maxDepth;
  final int maxItems;
  final Set<Object> _path = HashSet<Object>.identity();
  final List<String> opaque = <String>[];
  bool truncated = false;
  ValueKind? topKind;
  int _nodes = 0;

  void _kind(int depth, ValueKind k) {
    if (depth == 0) topKind = k;
  }

  static _Node _marker(String text) => _Node.scalar(text, null);

  _Node resolve(Object? v, int depth, {String? typeOverride}) {
    if (v == null || v is bool || v is String) {
      _kind(depth, ValueKind.primitive);
      return _Node.scalar(v, typeOverride ?? DevtoolsValueFormatter.typeLabel(v));
    }
    if (v is num) {
      _kind(depth, ValueKind.primitive);
      return _Node.scalar(
        v.isFinite ? v : v.toString(),
        typeOverride ?? DevtoolsValueFormatter.typeLabel(v),
      );
    }
    if (++_nodes > DevtoolsValueFormatter._maxNodes) {
      truncated = true;
      return _marker('<truncated>');
    }
    if (depth > maxDepth) {
      truncated = true;
      return _marker('<max depth reached: ${DevtoolsValueFormatter._safeType(v)}>');
    }
    if (!_path.add(v)) {
      return _marker('<cycle: ${DevtoolsValueFormatter._safeType(v)}>');
    }
    try {
      return _resolveObject(v, depth, typeOverride);
    } finally {
      _path.remove(v);
    }
  }

  _Node _resolveObject(Object v, int depth, String? typeOverride) {
    final label = typeOverride ?? DevtoolsValueFormatter.typeLabel(v);
    if (v is Map) {
      _kind(depth, ValueKind.structured);
      final out = <_Child>[];
      var i = 0;
      for (final e in v.entries) {
        if (i++ >= maxItems) {
          truncated = true;
          out.add(_Child('...', _marker('${v.length - maxItems} more entries')));
          break;
        }
        out.add(_Child('${e.key}', resolve(e.value, depth + 1)));
      }
      return _Node.map(out, label);
    }
    if (v is Iterable) {
      _kind(depth, ValueKind.structured);
      final out = <_Child>[];
      var i = 0;
      for (final e in v) {
        if (i++ >= maxItems) {
          truncated = true;
          out.add(_Child('', _marker('... more items')));
          break;
        }
        out.add(_Child('', resolve(e, depth + 1)));
      }
      return _Node.list(out, label);
    }

    // toJson() / toMap(), duck-typed. The result is shown under the object's
    // own type.
    for (final call in <Object? Function(dynamic)>[
      (o) => o.toJson(), // ignore: avoid_dynamic_calls
      (o) => o.toMap(), // ignore: avoid_dynamic_calls
    ]) {
      Object? result;
      var ok = false;
      try {
        result = call(v);
        ok = true;
      } catch (_) {
        ok = false;
      }
      if (ok) {
        _kind(depth, ValueKind.json);
        return resolve(result, depth + 1, typeOverride: label);
      }
    }

    if (v is Enum) {
      _kind(depth, ValueKind.enumValue);
      return _Node.scalar(v.name, label);
    }

    String text;
    try {
      text = v.toString();
    } catch (_) {
      text = "Instance of '${DevtoolsValueFormatter._safeType(v)}'";
    }
    if (DevtoolsValueFormatter.isDefaultToString(text)) {
      _kind(depth, ValueKind.opaque);
      final type = DevtoolsValueFormatter._safeType(v);
      if (!opaque.contains(type)) opaque.add(type);
    } else {
      _kind(depth, ValueKind.text);
    }
    return _Node.scalar(text, label);
  }
}
