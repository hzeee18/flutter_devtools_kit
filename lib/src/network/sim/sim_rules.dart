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
  static const SimDelayRule edge = SimDelayRule(
    enabled: true,
    delay: Duration(milliseconds: 1600),
    jitter: Duration(milliseconds: 500),
  );
  static const SimDelayRule threeG = SimDelayRule(
    enabled: true,
    delay: Duration(milliseconds: 700),
    jitter: Duration(milliseconds: 200),
  );
  static const SimDelayRule fourG = SimDelayRule(
    enabled: true,
    delay: Duration(milliseconds: 170),
    jitter: Duration(milliseconds: 60),
  );
  static const SimDelayRule wifi = SimDelayRule(
    enabled: true,
    delay: Duration(milliseconds: 40),
    jitter: Duration(milliseconds: 15),
  );

  /// Kept for apps already setting them; the page offers named network types
  /// instead, and the Delay / Jitter fields cover any other value.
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

/// Randomly dropped requests: a bad signal, not a dead one.
///
/// Every other effect is all-or-nothing — switch it on and *every* request is
/// failed or answered. Real flaky networks let most requests through and lose
/// the rest, which is what finds double-taps, missing retries and spinners
/// that never end. So this stacks on top of the chosen effect rather than
/// replacing it: the survivors still get whatever was configured.
@immutable
class SimLossRule {
  const SimLossRule({this.enabled = false, this.percent = 20});

  final bool enabled;

  /// Share of requests to drop, 0-100. 0 drops none, 100 drops all.
  final int percent;

  SimLossRule copyWith({bool? enabled, int? percent}) =>
      SimLossRule(enabled: enabled ?? this.enabled, percent: percent ?? this.percent);

  @override
  bool operator ==(Object other) =>
      other is SimLossRule && other.enabled == enabled && other.percent == percent;

  @override
  int get hashCode => Object.hash(enabled, percent);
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

/// What a simulation does to a matching request. Exactly one applies.
///
/// [SimRules] keeps `offline`, `error` and `mock` as separate flags, and
/// `NetworkSimStore.plan` resolves them in a fixed order, so two of them being
/// on means one is silently dead. Worse, two of those flags do the same thing:
/// a forced `SimErrorKind.status` and a mock both answer with a status, a body
/// and headers without touching the network.
///
/// Only one distinction survives that: either the transport fails, or it
/// answers. These are those two, plus doing nothing.
enum SimEffect {
  /// The request goes out for real (latency may still be added).
  passThrough,

  /// The transport fails; see [SimRules.failure] for how.
  fail,

  /// A response of the user's choosing comes back; nothing is sent.
  respond,
}

/// How the transport fails under [SimEffect.fail].
///
/// Flattens the `offline` flag and the four transport kinds of [SimErrorKind]
/// into the one list a user picks from. `SimErrorKind.status` is absent on
/// purpose: it is a response, not a failure.
enum SimFailure { offline, connectionTimeout, receiveTimeout, connectionRefused, noRoute }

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
    this.loss = const SimLossRule(),
  });

  /// Everything fails immediately as if there were no connectivity.
  final bool offline;
  final SimDelayRule delay;
  final SimErrorRule error;
  final SimMockRule mock;

  /// Share of requests dropped at random; stacks on top of [effect].
  final SimLossRule loss;

  /// Whether any rule would change a request.
  bool get anyActive => offline || delay.enabled || error.enabled || mock.enabled || loss.enabled;

  /// The one effect that will actually apply, following the order `plan` uses.
  SimEffect get effect {
    if (offline) return SimEffect.fail;
    if (error.enabled) {
      return error.kind == SimErrorKind.status ? SimEffect.respond : SimEffect.fail;
    }
    if (mock.enabled) return SimEffect.respond;
    return SimEffect.passThrough;
  }

  /// Which failure [SimEffect.fail] would produce. Meaningful only for that
  /// effect; elsewhere it reports the kind that would be used if chosen.
  SimFailure get failure {
    if (offline) return SimFailure.offline;
    return switch (error.kind) {
      SimErrorKind.connectionTimeout => SimFailure.connectionTimeout,
      SimErrorKind.receiveTimeout => SimFailure.receiveTimeout,
      SimErrorKind.connectionRefused => SimFailure.connectionRefused,
      SimErrorKind.noRoute => SimFailure.noRoute,
      // A forced status is a response; with no failure chosen yet, losing
      // connectivity is the one a tester means most often.
      SimErrorKind.status => SimFailure.offline,
    };
  }

  /// Same rules with [choice] in force and nothing else armed, so no setting
  /// can be on yet unreachable. What was typed into the effects not chosen
  /// survives, so switching back and forth loses nothing, and [delay] is never
  /// touched: it stacks on top of any effect.
  SimRules withEffect(SimEffect choice) => switch (choice) {
    SimEffect.passThrough => SimRules(
      delay: delay,
      loss: loss,
      error: error.copyWith(enabled: false),
      mock: mock.copyWith(enabled: false),
    ),
    SimEffect.fail => withFailure(failure),
    // `mock` is the canonical way to answer; a forced status reads back as
    // this effect but is never written any more.
    SimEffect.respond => SimRules(
      delay: delay,
      loss: loss,
      error: error.copyWith(enabled: false),
      mock: mock.copyWith(enabled: true),
    ),
  };

  /// These rules with exactly one effect armed, and a forced status folded
  /// into [mock].
  ///
  /// Rules can arrive from app code (`DevtoolsConfig.networkSim`, `update`,
  /// `configure`) with two effects set at once, or using 0.2.0's
  /// `SimErrorKind.status` — which does the same thing as a mock but is a
  /// different field, so the page would edit one while the other fired.
  /// Normalising on the way in means what is on screen is always what runs.
  /// Behaviour is preserved: the same status and body still come back.
  SimRules get normalized {
    // Same order plan() resolves in, or normalising would change which effect
    // wins: offline beats a forced status, not the other way round.
    if (offline) return withFailure(SimFailure.offline);
    if (error.enabled && error.kind == SimErrorKind.status) {
      return SimRules(
        delay: delay,
        loss: loss,
        error: error.copyWith(enabled: false),
        mock: mock.copyWith(enabled: true, statusCode: error.statusCode, body: error.body),
      );
    }
    return withEffect(effect);
  }

  /// Same rules failing with [choice]. Implies [SimEffect.fail].
  SimRules withFailure(SimFailure choice) => SimRules(
    offline: choice == SimFailure.offline,
    delay: delay,
    loss: loss,
    error: error.copyWith(
      enabled: choice != SimFailure.offline,
      kind: switch (choice) {
        // Disabled anyway, so the kind is simply left as it was.
        SimFailure.offline => error.kind,
        SimFailure.connectionTimeout => SimErrorKind.connectionTimeout,
        SimFailure.receiveTimeout => SimErrorKind.receiveTimeout,
        SimFailure.connectionRefused => SimErrorKind.connectionRefused,
        SimFailure.noRoute => SimErrorKind.noRoute,
      },
    ),
    mock: mock.copyWith(enabled: false),
  );

  SimRules copyWith({
    bool? offline,
    SimDelayRule? delay,
    SimErrorRule? error,
    SimMockRule? mock,
    SimLossRule? loss,
  }) => SimRules(
    offline: offline ?? this.offline,
    delay: delay ?? this.delay,
    error: error ?? this.error,
    mock: mock ?? this.mock,
    loss: loss ?? this.loss,
  );

  @override
  bool operator ==(Object other) =>
      other is SimRules &&
      other.offline == offline &&
      other.delay == delay &&
      other.error == error &&
      other.mock == mock &&
      other.loss == loss;

  @override
  int get hashCode => Object.hash(offline, delay, error, mock, loss);
}

/// Where the rules for a request come from. The global switch answers the same
/// rules for every request; per-endpoint rules would match on [uri] / [method].
abstract interface class SimRuleSource {
  /// Rules for the request, or `null` when it is not affected.
  SimRules? rulesFor(Uri uri, String method);
}
