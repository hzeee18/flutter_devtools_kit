import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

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

  /// Flips only when the master switch does; the floating menu listens to it
  /// to show the green "simulation is on" dot.
  final ValueNotifier<bool> active = ValueNotifier<bool>(false);

  /// Master switch. Off means zero interference.
  bool get enabled => _enabled;

  SimRules get rules => _rules;

  void setEnabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    active.value = value;
    notifyListeners();
  }

  /// Replaces the rules. Forced error and mock are mutually exclusive: when
  /// both arrive enabled, the one that was already on is switched off.
  void update(SimRules next) {
    var r = next;
    if (r.error.enabled && r.mock.enabled) {
      r = _rules.mock.enabled && !_rules.error.enabled
          ? r.copyWith(mock: r.mock.copyWith(enabled: false))
          : r.copyWith(error: r.error.copyWith(enabled: false));
    }
    if (r == _rules) return;
    _rules = r;
    notifyListeners();
  }

  /// Applies code-set defaults (`DevtoolsConfig.networkSim`).
  void configure({required bool enabled, required SimRules rules}) {
    _rules = rules;
    setEnabled(enabled);
    notifyListeners();
  }

  /// Back to everything off.
  void reset() {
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
  SimRules? rulesFor(Uri uri, String method) => _rules;

  /// What to do with this request, or `null` when it is left alone (switch
  /// off, nothing configured, or an exempt zone).
  SimPlan? plan(Uri uri, String method) {
    if (!_enabled || _inExemptZone) return null;
    final r = rulesFor(uri, method);
    if (r == null || !r.anyActive) return null;

    // Offline wins over everything and fails at once (no latency).
    if (r.offline) return const SimPlan(delay: Duration.zero, outcome: SimOutcome.offline);

    final delay = r.delay.enabled ? _delayOf(r.delay) : Duration.zero;
    if (r.error.enabled) {
      final e = r.error;
      return switch (e.kind) {
        SimErrorKind.connectionTimeout => SimPlan(
          delay: delay,
          outcome: SimOutcome.connectionTimeout,
        ),
        SimErrorKind.receiveTimeout => SimPlan(delay: delay, outcome: SimOutcome.receiveTimeout),
        SimErrorKind.connectionRefused => SimPlan(
          delay: delay,
          outcome: SimOutcome.connectionRefused,
        ),
        SimErrorKind.noRoute => SimPlan(delay: delay, outcome: SimOutcome.noRoute),
        SimErrorKind.status => SimPlan(
          delay: delay,
          outcome: SimOutcome.status,
          statusCode: e.statusCode,
          body: e.body,
          headers: <String, String>{'content-type': SimErrors.contentTypeFor(e.body)},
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
      );
    }
    return delay > Duration.zero ? SimPlan(delay: delay, outcome: SimOutcome.none) : null;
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
