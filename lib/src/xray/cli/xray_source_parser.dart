import '../core/xray_catalog.dart';
import '../core/xray_naming.dart';
import 'xray_cli_models.dart';
import 'xray_tokenizer.dart';

/// Finds target widget constructor calls in Dart source (token based, no
/// analyzer dependency). Pure Dart.
class XraySourceParser {
  const XraySourceParser._();

  static const Set<String> _noCallBefore = <String>{
    'class',
    'extends',
    'implements',
    'with',
    'mixin',
    'typedef',
    'is',
    'as',
    'on',
    'enum',
  };

  static List<XrayParsedCall> parse({
    required String source,
    required String filePath,
    Set<String> customTargets = const <String>{},
    bool includeAll = false,
    Set<String>? onlyTypes,
  }) {
    final tokens = XrayTokenizer.tokenize(source);
    if (tokens.isEmpty) return const <XrayParsedCall>[];

    final lineStarts = _lineStarts(source);
    final fileScreen = XrayNaming.screenName(filePath);
    final classes = _classSpans(tokens, fileScreen);
    final consts = _constSpans(tokens);
    final identifiedChildren = _identifiedSemanticsChildren(tokens);

    final out = <XrayParsedCall>[];
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      if (!t.isIdent) continue;
      if (i > 0) {
        final prev = tokens[i - 1];
        if (prev.isIdent && _noCallBefore.contains(prev.lexeme)) continue;
        if (prev.lexeme == '.') continue;
      }
      final header = matchHeader(tokens, i);
      if (header == null) continue;
      final type = XrayCatalog.normalize(header.rawType);
      // Selection mode: exactly the picked widget types, whatever they are.
      if (onlyTypes != null) {
        if (!onlyTypes.contains(type)) continue;
      } else if (!XrayCatalog.isTarget(type, custom: customTargets, includeAll: includeAll)) {
        continue;
      }

      final open = header.openParen;
      final close = matchClose(tokens, open);
      if (close == null) continue;

      var screen = fileScreen;
      for (final s in classes) {
        if (t.start >= s.start && t.start <= s.end) screen = s.name;
      }

      int? immediate;
      if (i > 0 && tokens[i - 1].isIdent && tokens[i - 1].lexeme == 'const') {
        immediate = tokens[i - 1].start;
      }
      final enclosing = <int>[
        for (final c in consts)
          if (c.constOffset != immediate && t.start >= c.start && tokens[close].end <= c.end)
            c.constOffset,
      ];

      final hasKey = hasNamedArg(tokens, open, close, 'key');
      final inIdentified = identifiedChildren.contains(t.start);
      final lc = _lineCol(lineStarts, t.start);
      final locations = <(int, int)>[lc];
      for (var k = i + 1; k < open; k++) {
        if (tokens[k].lexeme == '.' && k + 1 < open && tokens[k + 1].isIdent) {
          locations.add(_lineCol(lineStarts, tokens[k + 1].start));
          break;
        }
      }
      if (immediate != null) locations.add(_lineCol(lineStarts, immediate));

      out.add(
        XrayParsedCall(
          widgetType: type,
          screen: screen,
          start: t.start,
          end: tokens[close].end,
          openParen: tokens[open].start,
          closeParen: tokens[close].start,
          line: lc.$1,
          column: lc.$2,
          hasExistingId: hasKey || inIdentified,
          skipForConst: _inConstDeclaration(tokens, i, immediate != null),
          immediateConst: immediate,
          enclosingConsts: enclosing,
          label: onlyTypes != null && type == 'Text'
              ? _textLabel(tokens, open, close)
              : _label(tokens, open, close, type),
          locations: locations,
          inParameterDefault:
              onlyTypes != null && _inParameterDefault(tokens, i, immediate, consts, close),
        ),
      );
    }
    return out;
  }

  /// Existing ids in the file (Semantics identifiers and string ValueKeys).
  static Set<String> existingIds(String source) {
    final tokens = XrayTokenizer.tokenize(source);
    final ids = <String>{};
    for (var i = 0; i + 2 < tokens.length; i++) {
      if (tokens[i].isIdent &&
          tokens[i].lexeme == 'identifier' &&
          tokens[i + 1].lexeme == ':' &&
          tokens[i + 2].kind == XrayTokenKind.string) {
        ids.add(XrayTokenizer.unquote(tokens[i + 2].lexeme));
      } else if (tokens[i].isIdent &&
          tokens[i].lexeme == 'ValueKey' &&
          tokens[i + 1].lexeme == '(' &&
          tokens[i + 2].kind == XrayTokenKind.string) {
        ids.add(XrayTokenizer.unquote(tokens[i + 2].lexeme));
      }
    }
    return ids;
  }

  // ---- header / bracket matching -------------------------------------------

  /// Matches `Name[<T>][.named][<T>](` at [index].
  static ({String rawType, int openParen})? matchHeader(List<XrayToken> t, int index) {
    final name = t[index].lexeme;
    final first = name.startsWith('_') && name.length > 1 ? name.codeUnitAt(1) : name.codeUnitAt(0);
    if (first < 65 || first > 90) return null;
    var cur = index + 1;
    if (cur < t.length && t[cur].lexeme == '<') {
      final close = _closeAngle(t, cur);
      if (close == null) return null;
      cur = close + 1;
    }
    var raw = name;
    if (cur + 1 < t.length && t[cur].lexeme == '.' && t[cur + 1].isIdent) {
      raw = '$name.${t[cur + 1].lexeme}';
      cur += 2;
      if (cur < t.length && t[cur].lexeme == '<') {
        final close = _closeAngle(t, cur);
        if (close == null) return null;
        cur = close + 1;
      }
    }
    if (cur < t.length && t[cur].lexeme == '(') return (rawType: raw, openParen: cur);
    return null;
  }

  static int? _closeAngle(List<XrayToken> t, int open) {
    var depth = 0;
    for (var i = open; i < t.length; i++) {
      switch (t[i].lexeme) {
        case '<':
          depth++;
        case '>':
          depth--;
          if (depth == 0) return i;
        case '>>':
          depth -= 2;
          if (depth <= 0) return i;
        case '(' || '{' || ';' || '=':
          return null;
      }
    }
    return null;
  }

  static int? matchClose(List<XrayToken> t, int open) {
    final o = t[open].lexeme;
    final c = o == '(' ? ')' : (o == '[' ? ']' : '}');
    var depth = 0;
    for (var i = open; i < t.length; i++) {
      if (t[i].lexeme == o) {
        depth++;
      } else if (t[i].lexeme == c) {
        depth--;
        if (depth == 0) return i;
      }
    }
    return null;
  }

  // ---- spans -------------------------------------------------------------

  static List<({String name, int start, int end})> _classSpans(List<XrayToken> t, String fallback) {
    final spans = <({String name, int start, int end})>[];
    for (var i = 0; i + 2 < t.length; i++) {
      if (t[i].isIdent && t[i].lexeme == 'class' && t[i + 1].isIdent) {
        var b = i + 2;
        while (b < t.length && t[b].lexeme != '{' && t[b].lexeme != ';') {
          b++;
        }
        if (b < t.length && t[b].lexeme == '{') {
          final close = matchClose(t, b);
          if (close != null) {
            final n = XrayNaming.screenName(t[i + 1].lexeme);
            spans.add((name: n.isEmpty ? fallback : n, start: t[b].start, end: t[close].end));
          }
        }
      }
    }
    return spans;
  }

  static List<({int constOffset, int start, int end})> _constSpans(List<XrayToken> t) {
    final spans = <({int constOffset, int start, int end})>[];
    for (var i = 0; i + 1 < t.length; i++) {
      if (!(t[i].isIdent && t[i].lexeme == 'const')) continue;
      var cur = i + 1;
      if (t[cur].lexeme == '<') {
        final close = _closeAngle(t, cur);
        if (close != null) cur = close + 1;
      }
      if (cur < t.length && (t[cur].lexeme == '[' || t[cur].lexeme == '{')) {
        final close = matchClose(t, cur);
        if (close != null) {
          spans.add((constOffset: t[i].start, start: t[i].start, end: t[close].end));
        }
        continue;
      }
      if (cur < t.length && t[cur].isIdent) {
        final h = matchHeader(t, cur);
        if (h != null) {
          final close = matchClose(t, h.openParen);
          if (close != null) {
            spans.add((constOffset: t[i].start, start: t[i].start, end: t[close].end));
          }
        }
      }
    }
    return spans;
  }

  /// Start offsets of the direct `child:` of every `Semantics(identifier: ...)`.
  static Set<int> _identifiedSemanticsChildren(List<XrayToken> t) {
    final starts = <int>{};
    for (var i = 0; i + 1 < t.length; i++) {
      if (t[i].isIdent && t[i].lexeme == 'Semantics' && t[i + 1].lexeme == '(') {
        final open = i + 1;
        final close = matchClose(t, open);
        if (close == null) continue;
        if (!hasNamedArg(t, open, close, 'identifier')) continue;
        var idx = namedArgValue(t, open, close, 'child');
        if (idx == null) continue;
        if (t[idx].isIdent && t[idx].lexeme == 'const' && idx + 1 < close) idx++;
        starts.add(t[idx].start);
      }
    }
    return starts;
  }

  /// True when the call is initialising a `const` variable / field, where we
  /// cannot drop `const` without breaking the declaration.
  static bool _inConstDeclaration(List<XrayToken> t, int index, bool hasImmediateConst) {
    var depth = 0;
    for (var j = index - 1; j >= 0; j--) {
      final lex = t[j].lexeme;
      if (lex == ')' || lex == ']') {
        depth++;
      } else if (lex == '(' || lex == '[') {
        if (depth > 0) depth--;
      } else if (depth == 0 && (lex == ';' || lex == '{' || lex == '}')) {
        return false;
      } else if (depth == 0 && t[j].isIdent && lex == 'const') {
        // Declaration form: `const name =` / `const Type name =`.
        if (j == index - 1 && hasImmediateConst) continue;
        for (var k = j + 1; k < index && k < j + 8; k++) {
          if (t[k].lexeme == '=') return true;
          if (t[k].lexeme == '(') break;
        }
      }
    }
    return false;
  }

  // ---- arguments -----------------------------------------------------------

  /// Token index of the value of top-level named arg [name], or null.
  static int? namedArgValue(List<XrayToken> t, int open, int close, String name) {
    var depth = 0;
    for (var i = open + 1; i < close; i++) {
      final lex = t[i].lexeme;
      if (lex == '(' || lex == '[' || lex == '{') {
        depth++;
      } else if (lex == ')' || lex == ']' || lex == '}') {
        depth--;
      } else if (depth == 0 &&
          t[i].isIdent &&
          lex == name &&
          i + 2 <= close &&
          t[i + 1].lexeme == ':' &&
          i + 2 < close) {
        return i + 2;
      }
    }
    return null;
  }

  static bool hasNamedArg(List<XrayToken> t, int open, int close, String name) =>
      namedArgValue(t, open, close, name) != null;

  /// The first positional string of `Text('...')` (selection mode only).
  static String? _textLabel(List<XrayToken> t, int open, int close) {
    if (open + 1 < close && t[open + 1].kind == XrayTokenKind.string) {
      final s = XrayTokenizer.unquoteRaw(t[open + 1].lexeme);
      if (s.isNotEmpty) return s;
    }
    return null;
  }

  /// True when the call, or the outermost `const` around it, is the value of a
  /// parameter default (`{this.title = const Text('x')}`).
  static bool _inParameterDefault(
    List<XrayToken> t,
    int index,
    int? immediate,
    List<({int constOffset, int start, int end})> consts,
    int close,
  ) {
    final starts = <int>[t[index].start, ?immediate];
    for (final c in consts) {
      if (t[index].start >= c.start && t[close].end <= c.end) starts.add(c.start);
    }
    for (final from in starts) {
      var j = index;
      while (j > 0 && t[j].start > from) {
        j--;
      }
      if (j == 0 || t[j - 1].lexeme != '=') continue;
      if (_isParameterContext(t, j - 2)) return true;
    }
    return false;
  }

  /// Walking back from [k]: is the nearest unmatched opener a parameter list
  /// (`[` optional positionals, `{` after `(` or `,`)?
  static bool _isParameterContext(List<XrayToken> t, int k) {
    var depth = 0;
    for (; k >= 0; k--) {
      final lex = t[k].lexeme;
      if (lex == ')' || lex == ']' || lex == '}') {
        depth++;
      } else if (lex == '(' || lex == '[' || lex == '{') {
        if (depth > 0) {
          depth--;
          continue;
        }
        if (lex == '[') return true;
        if (lex == '{') {
          final before = k > 0 ? t[k - 1].lexeme : '';
          return before == '(' || before == ',';
        }
        return false;
      } else if (depth == 0 && lex == ';') {
        return false;
      }
    }
    return false;
  }

  // ---- labels --------------------------------------------------------------

  static String? _label(List<XrayToken> t, int open, int close, String type) {
    final isInput = type == 'TextField' || type == 'TextFormField' || type == 'CupertinoTextField';
    if (!isInput) {
      var depth = 0;
      for (var i = open + 1; i + 2 < close; i++) {
        final lex = t[i].lexeme;
        if (lex == '(' || lex == '[' || lex == '{') {
          depth++;
        } else if (lex == ')' || lex == ']' || lex == '}') {
          if (depth > 0) depth--;
        }
        if (depth <= 3 &&
            t[i].isIdent &&
            lex == 'Text' &&
            t[i + 1].lexeme == '(' &&
            t[i + 2].kind == XrayTokenKind.string) {
          final s = XrayTokenizer.unquote(t[i + 2].lexeme);
          if (s.isNotEmpty) return s;
        }
      }
    }
    for (final prop in const ['labelText', 'hintText', 'placeholder', 'label', 'tooltip']) {
      for (var i = open + 1; i + 2 < close; i++) {
        if (t[i].isIdent &&
            t[i].lexeme == prop &&
            t[i + 1].lexeme == ':' &&
            t[i + 2].kind == XrayTokenKind.string) {
          final s = XrayTokenizer.unquote(t[i + 2].lexeme);
          if (s.isNotEmpty) return s;
        }
      }
    }
    for (var i = open + 1; i + 2 < close; i++) {
      if (t[i].isIdent &&
          (t[i].lexeme == 'Icons' || t[i].lexeme == 'CupertinoIcons') &&
          t[i + 1].lexeme == '.' &&
          t[i + 2].isIdent) {
        return t[i + 2].lexeme;
      }
    }
    return null;
  }

  // ---- positions -----------------------------------------------------------

  static List<int> _lineStarts(String s) {
    final starts = <int>[0];
    for (var i = 0; i < s.length; i++) {
      if (s.codeUnitAt(i) == 10) starts.add(i + 1);
    }
    return starts;
  }

  static (int, int) _lineCol(List<int> starts, int offset) {
    var lo = 0;
    var hi = starts.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (starts[mid] <= offset) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    final line = hi < 0 ? 0 : hi;
    return (line + 1, offset - starts[line] + 1);
  }
}
