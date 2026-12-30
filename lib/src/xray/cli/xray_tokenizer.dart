/// Minimal Dart lexer: identifiers, string literals and single-char symbols.
/// Comments and whitespace are dropped. Pure Dart (no Flutter).
enum XrayTokenKind { identifier, string, symbol }

class XrayToken {
  const XrayToken(this.kind, this.lexeme, this.start, this.end);
  final XrayTokenKind kind;
  final String lexeme;
  final int start;
  final int end;
  bool get isIdent => kind == XrayTokenKind.identifier;
}

class XrayTokenizer {
  const XrayTokenizer._();

  static List<XrayToken> tokenize(String src) {
    final tokens = <XrayToken>[];
    final n = src.length;
    var i = 0;
    while (i < n) {
      final c = src.codeUnitAt(i);
      if (c == 32 || c == 9 || c == 10 || c == 13) {
        i++;
        continue;
      }
      if (c == 47 && i + 1 < n && src.codeUnitAt(i + 1) == 47) {
        while (i < n && src.codeUnitAt(i) != 10) {
          i++;
        }
        continue;
      }
      if (c == 47 && i + 1 < n && src.codeUnitAt(i + 1) == 42) {
        i += 2;
        var depth = 1;
        while (i < n && depth > 0) {
          if (src.codeUnitAt(i) == 47 && i + 1 < n && src.codeUnitAt(i + 1) == 42) {
            depth++;
            i += 2;
          } else if (src.codeUnitAt(i) == 42 && i + 1 < n && src.codeUnitAt(i + 1) == 47) {
            depth--;
            i += 2;
          } else {
            i++;
          }
        }
        continue;
      }
      final isRaw =
          (c == 114 || c == 82) &&
          i + 1 < n &&
          (src.codeUnitAt(i + 1) == 39 || src.codeUnitAt(i + 1) == 34);
      if (isRaw || c == 39 || c == 34) {
        final start = i;
        if (isRaw) i++;
        i = _skipString(src, i, raw: isRaw);
        tokens.add(XrayToken(XrayTokenKind.string, src.substring(start, i), start, i));
        continue;
      }
      if (_isIdentStart(c)) {
        final start = i++;
        while (i < n && _isIdentPart(src.codeUnitAt(i))) {
          i++;
        }
        tokens.add(XrayToken(XrayTokenKind.identifier, src.substring(start, i), start, i));
        continue;
      }
      if (c == 62 && i + 1 < n && src.codeUnitAt(i + 1) == 62) {
        tokens.add(XrayToken(XrayTokenKind.symbol, '>>', i, i + 2));
        i += 2;
        continue;
      }
      tokens.add(XrayToken(XrayTokenKind.symbol, src[i], i, i + 1));
      i++;
    }
    return tokens;
  }

  /// Returns the index just after the string literal that opens at [i].
  /// Interpolations `${...}` are skipped with brace matching so quotes nested
  /// inside them do not end the literal early.
  static int _skipString(String src, int i, {required bool raw}) {
    final n = src.length;
    final quote = src.codeUnitAt(i);
    final triple = i + 2 < n && src.codeUnitAt(i + 1) == quote && src.codeUnitAt(i + 2) == quote;
    i += triple ? 3 : 1;
    while (i < n) {
      final c = src.codeUnitAt(i);
      if (!raw && c == 92) {
        i += 2;
        continue;
      }
      if (!raw && c == 36 && i + 1 < n && src.codeUnitAt(i + 1) == 123) {
        i += 2;
        var depth = 1;
        while (i < n && depth > 0) {
          final d = src.codeUnitAt(i);
          if (d == 123) {
            depth++;
            i++;
          } else if (d == 125) {
            depth--;
            i++;
          } else if (d == 39 || d == 34) {
            i = _skipString(src, i, raw: false);
          } else {
            i++;
          }
        }
        continue;
      }
      if (triple) {
        if (c == quote &&
            i + 2 < n &&
            src.codeUnitAt(i + 1) == quote &&
            src.codeUnitAt(i + 2) == quote) {
          return i + 3;
        }
      } else {
        if (c == quote) return i + 1;
        if (c == 10) return i; // unterminated single-line string
      }
      i++;
    }
    return n;
  }

  static bool _isIdentStart(int c) =>
      (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c == 36;
  static bool _isIdentPart(int c) => _isIdentStart(c) || (c >= 48 && c <= 57);

  /// Text of a string literal without quotes; `$x` / `${x}` replaced by space.
  static String unquote(String literal) => _strip(literal)
      .replaceAll(RegExp(r'\$\{[^}]*\}'), ' ')
      .replaceAll(RegExp(r'\$[a-zA-Z_][a-zA-Z0-9_]*'), ' ')
      .trim();

  /// Like [unquote] but keeps `$x` / `${x}` interpolations as written.
  static String unquoteRaw(String literal) => _strip(literal).trim();

  static String _strip(String literal) {
    var raw = literal;
    if (raw.startsWith('r') || raw.startsWith('R')) raw = raw.substring(1);
    for (final q in const ["'''", '"""', "'", '"']) {
      if (raw.length >= q.length * 2 && raw.startsWith(q) && raw.endsWith(q)) {
        raw = raw.substring(q.length, raw.length - q.length);
        break;
      }
    }
    return raw;
  }
}
