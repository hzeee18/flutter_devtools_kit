import 'package:flutter/foundation.dart';

/// What a forced error looks like to the app.
enum SimErrorKind {
  /// The connection could not be established in time.
  connectionTimeout,

  /// The server accepted the connection but never answered in time.
  receiveTimeout,

  /// `Connection refused` (nothing listens on the port).
  connectionRefused,

  /// `No route to host` (network unreachable).
  noRoute,

  /// A normal HTTP response with a chosen status code (and optional body).
  status,
}

/// Added latency, optionally jittered so it is not perfectly uniform.
@immutable
class SimDelayRule {
  const SimDelayRule({
    this.enabled = false,
    this.delay = const Duration(milliseconds: 500),
    this.jitter = Duration.zero,
  });

  /// Named presets shown as chips on the Simulation page.
  static const SimDelayRule slow3g = SimDelayRule(
    enabled: true,
    delay: Duration(milliseconds: 1200),
    jitter: Duration(milliseconds: 400),
  );
  static const SimDelayRule twoG = SimDelayRule(
    enabled: true,
    delay: Duration(milliseconds: 3500),
    jitter: Duration(milliseconds: 1000),
  );
  static const SimDelayRule ms500 = SimDelayRule(enabled: true, delay: Duration(milliseconds: 500));
  static const SimDelayRule s2 = SimDelayRule(enabled: true, delay: Duration(seconds: 2));

  final bool enabled;

  /// Base latency.
  final Duration delay;

  /// The actual latency is `delay` plus a random value in `[-jitter, +jitter]`
  /// (never below zero).
  final Duration jitter;

  SimDelayRule copyWith({bool? enabled, Duration? delay, Duration? jitter}) => SimDelayRule(
    enabled: enabled ?? this.enabled,
    delay: delay ?? this.delay,
    jitter: jitter ?? this.jitter,
  );

  @override
  bool operator ==(Object other) =>
      other is SimDelayRule &&
      other.enabled == enabled &&
      other.delay == delay &&
      other.jitter == jitter;

  @override
  int get hashCode => Object.hash(enabled, delay, jitter);
}

/// A forced failure: a transport error or a chosen status code.
@immutable
class SimErrorRule {
  const SimErrorRule({
    this.enabled = false,
    this.kind = SimErrorKind.status,
    this.statusCode = 500,
    this.body = '',
  });

  /// Status codes offered as chips.
  static const List<int> commonStatusCodes = <int>[400, 401, 403, 404, 429, 500, 502, 503];

  final bool enabled;
  final SimErrorKind kind;

  /// Used when [kind] is [SimErrorKind.status].
  final int statusCode;

  /// Optional response body for [SimErrorKind.status].
  final String body;

  SimErrorRule copyWith({bool? enabled, SimErrorKind? kind, int? statusCode, String? body}) =>
      SimErrorRule(
        enabled: enabled ?? this.enabled,
        kind: kind ?? this.kind,
        statusCode: statusCode ?? this.statusCode,
        body: body ?? this.body,
      );

  @override
  bool operator ==(Object other) =>
      other is SimErrorRule &&
      other.enabled == enabled &&
      other.kind == kind &&
      other.statusCode == statusCode &&
      other.body == body;

  @override
  int get hashCode => Object.hash(enabled, kind, statusCode, body);
}

/// A made-up response: nothing goes over the network.
@immutable
class SimMockRule {
  const SimMockRule({
    this.enabled = false,
    this.statusCode = 200,
    this.headers = const <String, String>{},
    this.body = '{}',
  });

  final bool enabled;
  final int statusCode;
  final Map<String, String> headers;

  /// The response body, normally JSON (validated by the Simulation page).
  final String body;

  SimMockRule copyWith({
    bool? enabled,
    int? statusCode,
    Map<String, String>? headers,
    String? body,
  }) => SimMockRule(
    enabled: enabled ?? this.enabled,
    statusCode: statusCode ?? this.statusCode,
    headers: headers ?? this.headers,
    body: body ?? this.body,
  );

  @override
  bool operator ==(Object other) =>
      other is SimMockRule &&
      other.enabled == enabled &&
      other.statusCode == statusCode &&
      other.body == body &&
      mapEquals(other.headers, headers);

  @override
  int get hashCode => Object.hash(enabled, statusCode, body, Object.hashAll(headers.entries));
}

/// One set of rules. Today exactly one instance exists (global scope); a
/// per-endpoint feature would hold several, each behind a matcher, and answer
/// [SimRuleSource.rulesFor] with the first match.
@immutable
class SimRules {
  const SimRules({
    this.offline = false,
    this.delay = const SimDelayRule(),
    this.error = const SimErrorRule(),
    this.mock = const SimMockRule(),
  });

  /// Everything fails immediately as if there were no connectivity.
  final bool offline;
  final SimDelayRule delay;
  final SimErrorRule error;
  final SimMockRule mock;

  /// Whether any rule would change a request.
  bool get anyActive => offline || delay.enabled || error.enabled || mock.enabled;

  SimRules copyWith({bool? offline, SimDelayRule? delay, SimErrorRule? error, SimMockRule? mock}) =>
      SimRules(
        offline: offline ?? this.offline,
        delay: delay ?? this.delay,
        error: error ?? this.error,
        mock: mock ?? this.mock,
      );

  @override
  bool operator ==(Object other) =>
      other is SimRules &&
      other.offline == offline &&
      other.delay == delay &&
      other.error == error &&
      other.mock == mock;

  @override
  int get hashCode => Object.hash(offline, delay, error, mock);
}

/// Where the rules for a request come from. The global switch answers the same
/// rules for every request; per-endpoint rules would match on [uri] / [method].
abstract interface class SimRuleSource {
  /// Rules for the request, or `null` when it is not affected.
  SimRules? rulesFor(Uri uri, String method);
}
