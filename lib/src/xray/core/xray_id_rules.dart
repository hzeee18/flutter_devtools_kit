/// Why a custom id is rejected.
enum XrayIdProblem {
  empty,
  whitespace,
  uppercase,
  leadingDigit,
  invalidChars,
  underscores,
  tooLong,
}

/// Result of checking a custom id: [problem] blocks saving, [clash] only warns.
class XrayIdCheck {
  const XrayIdCheck({this.problem, this.clash = false});

  final XrayIdProblem? problem;

  /// Another id in the current selection or scan is identical.
  final bool clash;

  bool get isValid => problem == null;
}

/// Rules for ids typed by hand on the device. Pure Dart.
///
/// Valid means snake_case: `[a-z][a-z0-9]*(_[a-z0-9]+)*`, at most [maxLength]
/// characters. Such an id passes through the CLI sanitizer unchanged.
class XrayIdRules {
  const XrayIdRules._();

  static const int maxLength = 80;

  static final RegExp _valid = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');
  static final RegExp _space = RegExp(r'\s');
  static final RegExp _upper = RegExp(r'[A-Z]');

  /// First problem of [raw] (ends already trimmed by the caller), or null.
  static XrayIdProblem? validate(String raw) {
    if (raw.isEmpty) return XrayIdProblem.empty;
    if (_space.hasMatch(raw)) return XrayIdProblem.whitespace;
    if (raw.codeUnitAt(0) >= 48 && raw.codeUnitAt(0) <= 57) return XrayIdProblem.leadingDigit;
    if (_upper.hasMatch(raw)) return XrayIdProblem.uppercase;
    if (RegExp(r'[^a-z0-9_]').hasMatch(raw)) return XrayIdProblem.invalidChars;
    if (!_valid.hasMatch(raw)) return XrayIdProblem.underscores;
    if (raw.length > maxLength) return XrayIdProblem.tooLong;
    return null;
  }

  /// [validate] plus the clash warning against [taken] (ids of other widgets).
  static XrayIdCheck check(String raw, {Iterable<String> taken = const <String>[]}) {
    final text = raw.trim();
    final problem = validate(text);
    return XrayIdCheck(problem: problem, clash: problem == null && taken.contains(text));
  }
}
