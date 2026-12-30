import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'sim_endpoint.dart';
import 'sim_plan.dart';
import 'sim_rules.dart';

/// Runtime state of Network Simulation (fault injection).
///
/// **Scope: global.** One set of [rules] applies to every request. The paths
/// never read [rules] directly: they ask [plan], which goes through a
/// [SimRuleSource] ([rulesFor]). Per-endpoint rules would only need a
/// different source (a list of matchers) behind the same call.
///
/// Created lazily by `NetworkStore.sim`, so a disabled kit never allocates it.
class NetworkSimStore extends ChangeNotifier implements SimRuleSource {
  NetworkSimStore({Random? random}) : _random = random ?? Random();

  static const Object _exemptKey = #flutterDevtoolsKitSimExempt;

  final Random _random;
  bool _enabled = false;
  SimRules _rules = const SimRules();

  /// Endpoint rules, in the order they are tried. Memory only: nothing here
  /// survives a restart.
  final List<SimEndpointRule> _endpoints = <SimEndpointRule>[];

  /// Flips only when the master switch does; the floating menu listens to it
  /// to show the green "simulation is on" dot.
  final ValueNotifier<bool> active = ValueNotifier<bool>(false);

  /// Master switch. Off means zero interference.
  bool get enabled => _enabled;

  SimRules get rules => _rules;

  int _lossConsidered = 0;
  int _lossDropped = 0;

  /// How many requests the loss draw was run for, and how many it dropped.
  /// Only counted while loss is on, so the share means what it says.
  int get lossConsidered => _lossConsidered;
  int get lossDropped => _lossDropped;

  /// Share actually dropped so far, 0..1. A draw is random, so the real share
  /// drifts from the one asked for — this is what happened, not what was set.
  double get lossRate => _lossConsidered == 0 ? 0 : _lossDropped / _lossConsidered;

  /// Whether anything at all would alter a request: the global rules, or any
  /// enabled endpoint rule that actually does something. A rule that matches
  /// but simulates nothing changes no request, so it does not count.
  bool get anyActive => _rules.anyActive || _endpoints.any((r) => r.enabled && r.rules.anyActive);

  /// The endpoint rules, first-matched-first.
  List<SimEndpointRule> get endpointRules => List<SimEndpointRule>.unmodifiable(_endpoints);

  void addEndpointRule(SimEndpointRule rule) {
    _endpoints.add(rule);
    notifyListeners();
  }

  void updateEndpointRule(int index, SimEndpointRule rule) {
    if (index < 0 || index >= _endpoints.length) return;
    _endpoints[index] = rule;
    notifyListeners();
  }

  void removeEndpointRule(int index) {
    if (index < 0 || index >= _endpoints.length) return;
    _endpoints.removeAt(index);
    notifyListeners();
  }

  /// Moves the rule at [from] to [to], which changes which rule wins when both
  /// match the same request.
  void moveEndpointRule(int from, int to) {
    if (from < 0 || from >= _endpoints.length) return;
    final target = to.clamp(0, _endpoints.length - 1);
    final rule = _endpoints.removeAt(from);
    _endpoints.insert(target, rule);
    notifyListeners();
  }

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    active.value = value;
    notifyListeners();
  }

  /// Replaces the rules. Forced error and mock are mutually exclusive: when
  /// both arrive enabled, the one that was already on is switched off.
  void update(SimRules next) {
    // One armed effect, always: the old guard here covered only error-vs-mock
    // and left offline-vs-mock reachable, which is the same silent-override
    // defect SimEffect exists to kill.
    final r = next.normalized;
    if (r == _rules) return;
    _rules = r;
    notifyListeners();
  }

  /// Applies code-set defaults (`DevtoolsConfig.networkSim`).
  void configure({required bool enabled, required SimRules rules}) {
    _rules = rules.normalized;
    setEnabled(enabled);
    notifyListeners();
  }

  /// Back to everything off.
  void reset() {
    _endpoints.clear();
    _lossConsidered = 0;
    _lossDropped = 0;
    _rules = const SimRules();
    if (_enabled) {
      _enabled = false;
      active.value = false;
    }
    notifyListeners();
  }

  /// Runs [body] with simulation suspended: requests started inside (in this
  /// zone) are never delayed, failed or mocked. For requests the kit itself
  /// makes.
  static R runExempt<R>(R Function() body) =>
      Zone.current.fork(zoneValues: <Object?, Object?>{_exemptKey: true}).run(body);

  static bool get _inExemptZone => Zone.current[_exemptKey] == true;

  @override
  SimRules? rulesFor(Uri uri, String method) => _resolve(uri, method).$1;

  /// The rules that apply, and the pattern that chose them (null for the
  /// global ones). The first enabled rule that matches wins and the rest are
  /// not consulted — including when it simulates nothing, which is how "let
  /// this one endpoint through" works.
  (SimRules, String?) _resolve(Uri uri, String method) {
    for (final rule in _endpoints) {
      if (rule.enabled && rule.matcher.matches(uri, method)) {
        return (rule.rules, rule.matcher.pattern);
      }
    }
    return (_rules, null);
  }

  /// Draws for packet loss, returning the plan for a dropped request or null.
  ///
  /// **Call once per request, from the layer that owns its entry.** Dio and
  /// `package:http` both sit on `dart:io`, so every request passes two capture
  /// layers. Asking [plan] twice was harmless while it was a pure function of
  /// the rules — the second answer matched the first and was discarded. A draw
  /// is not pure: asking twice re-rolls, which makes the real loss rate
  /// `1-(1-p)^2` and leaves the drop without a record when the second roll is
  /// the one that fires.
  SimPlan? lossDraw(Uri uri, String method) {
    if (!_enabled || _inExemptZone) return null;
    final (r, pattern) = _resolve(uri, method);
    if (!r.loss.enabled) return null;
    _lossConsidered++;
    if (_random.nextInt(100) >= r.loss.percent) return null;
    _lossDropped++;
    return SimPlan(
      delay: r.delay.enabled ? _delayOf(r.delay) : Duration.zero,
      outcome: SimOutcome.connectionTimeout,
      pattern: pattern,
    );
  }

  /// What to do with this request, or `null` when it is left alone (switch
  /// off, nothing configured, or an exempt zone).
  SimPlan? plan(Uri uri, String method) {
    if (!_enabled || _inExemptZone) return null;
    final (r, pattern) = _resolve(uri, method);
    if (!r.anyActive) {
      // An endpoint rule that lets the request through is still the reason it
      // was not simulated. Recording it keeps "everything fails except this
      // one" distinguishable from "my pattern never matched", which is the
      // failure this feature must not have.
      return pattern == null
          ? null
          : SimPlan(delay: Duration.zero, outcome: SimOutcome.none, pattern: pattern);
    }

    // Offline wins over everything and fails at once (no latency).
    if (r.offline) {
      return SimPlan(delay: Duration.zero, outcome: SimOutcome.offline, pattern: pattern);
    }

    final delay = r.delay.enabled ? _delayOf(r.delay) : Duration.zero;
    if (r.error.enabled) {
      final e = r.error;
      return switch (e.kind) {
        SimErrorKind.connectionTimeout => SimPlan(
          delay: delay,
          outcome: SimOutcome.connectionTimeout,
          pattern: pattern,
        ),
        SimErrorKind.receiveTimeout => SimPlan(
          delay: delay,
          outcome: SimOutcome.receiveTimeout,
          pattern: pattern,
        ),
        SimErrorKind.connectionRefused => SimPlan(
          delay: delay,
          outcome: SimOutcome.connectionRefused,
          pattern: pattern,
        ),
        SimErrorKind.noRoute => SimPlan(
          delay: delay,
          outcome: SimOutcome.noRoute,
          pattern: pattern,
        ),
        SimErrorKind.status => SimPlan(
          delay: delay,
          outcome: SimOutcome.status,
          statusCode: e.statusCode,
          body: e.body,
          headers: <String, String>{'content-type': SimErrors.contentTypeFor(e.body)},
          pattern: pattern,
        ),
      };
    }
    if (r.mock.enabled) {
      final m = r.mock;
      // Lower-cased like every real client reports them.
      final headers = <String, String>{
        for (final e in m.headers.entries) e.key.toLowerCase(): e.value,
      };
      if (!headers.containsKey('content-type')) {
        headers['content-type'] = SimErrors.contentTypeFor(m.body);
      }
      return SimPlan(
        delay: delay,
        outcome: SimOutcome.mock,
        statusCode: m.statusCode,
        body: m.body,
        headers: headers,
        pattern: pattern,
      );
    }
    return delay > Duration.zero
        ? SimPlan(delay: delay, outcome: SimOutcome.none, pattern: pattern)
        : null;
  }

  Duration _delayOf(SimDelayRule d) {
    final j = d.jitter.inMilliseconds;
    final offset = j <= 0 ? 0 : _random.nextInt(2 * j + 1) - j;
    final ms = d.delay.inMilliseconds + offset;
    return Duration(milliseconds: ms < 0 ? 0 : ms);
  }

  @override
  void dispose() {
    active.dispose();
    super.dispose();
  }
}
