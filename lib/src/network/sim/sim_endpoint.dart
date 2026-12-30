import 'package:flutter/foundation.dart';

import 'sim_rules.dart';

/// Which requests a rule applies to: an HTTP method and a URL pattern.
///
/// The pattern is matched against `host + path` — no scheme, no port, no query
/// — so a rule keeps working against another environment or a changing query.
/// `*` stands for any run of characters, `/` included; everything else is
/// literal, so a pattern carrying `.` or `+` means those characters.
@immutable
class SimMatcher {
  const SimMatcher({this.method = anyMethod, this.pattern = ''});

  /// [method] value that accepts every HTTP method.
  static const String anyMethod = '*';

  /// An HTTP method, or [anyMethod]. Compared case-insensitively.
  final String method;

  /// `host/path` with `*` as the wildcard. Blank matches nothing.
  final String pattern;

  /// The part of [uri] a pattern is written against.
  static String targetOf(Uri uri) => '${uri.host}${uri.path}';

  /// A pattern that matches exactly [uri] — what the editor starts from when a
  /// rule is created out of a request that was seen.
  static String patternFor(Uri uri) => targetOf(uri);

  /// Whether this rule covers [uri] called with [requestMethod].
  bool matches(Uri uri, String requestMethod) {
    final p = pattern.trim();
    // A half-typed rule must cover nothing rather than everything.
    if (p.isEmpty) return false;
    if (method.trim() != anyMethod &&
        method.trim().toUpperCase() != requestMethod.trim().toUpperCase()) {
      return false;
    }
    return _regexOf(p).hasMatch(targetOf(uri).toLowerCase());
  }

  /// Anchored at both ends, so a pattern without a wildcard is exact rather
  /// than a prefix. Escaping first and only then re-enabling `*` is what keeps
  /// regex metacharacters literal.
  static RegExp _regexOf(String pattern) {
    final escaped = RegExp.escape(pattern.toLowerCase()).replaceAll(RegExp.escape('*'), '.*');
    return RegExp('^$escaped\$');
  }

  @override
  bool operator ==(Object other) =>
      other is SimMatcher && other.method == method && other.pattern == pattern;

  @override
  int get hashCode => Object.hash(method, pattern);

  @override
  String toString() => '$method $pattern';
}

/// One entry of the endpoint rule list: what to match, and what to do.
@immutable
class SimEndpointRule {
  const SimEndpointRule({
    required this.matcher,
    this.rules = const SimRules(),
    this.enabled = true,
  });

  final SimMatcher matcher;

  /// What happens to a request this rule claims. Empty rules are legitimate:
  /// they let one endpoint through while the global rules hit everything else.
  final SimRules rules;

  /// A disabled rule is skipped without claiming its requests.
  final bool enabled;

  SimEndpointRule copyWith({SimMatcher? matcher, SimRules? rules, bool? enabled}) =>
      SimEndpointRule(
        matcher: matcher ?? this.matcher,
        rules: rules ?? this.rules,
        enabled: enabled ?? this.enabled,
      );

  @override
  bool operator ==(Object other) =>
      other is SimEndpointRule &&
      other.matcher == matcher &&
      other.rules == rules &&
      other.enabled == enabled;

  @override
  int get hashCode => Object.hash(matcher, rules, enabled);
}
