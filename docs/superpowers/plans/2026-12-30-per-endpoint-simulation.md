# Per-endpoint network simulation — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a tester aim simulation rules at one endpoint, chosen on the device, instead of altering every request.

**Architecture:** `NetworkSimStore` gains an ordered list of `SimEndpointRule` (a matcher plus a `SimRules`). `rulesFor(uri, method)` — which already receives both arguments and currently ignores them — returns the first enabled rule that matches, else the existing global rules. Nothing downstream changes: the three capture paths already go through `plan()`.

**Tech Stack:** Dart / Flutter, no new dependencies. Existing: `SimRules`, `SimEffect`, `SimFailure`, `SimPlan`.

**Spec:** `docs/superpowers/specs/2026-12-30-per-endpoint-simulation-design.md`

## Global Constraints

- No new package dependency.
- `flutter_devtools_kit` is published at 0.2.0: `SimRules`, `SimErrorKind`, `SimMockRule`, `NetworkSimStore.rules` and `SimRuleSource` keep their current behaviour. Additions only.
- Every user-visible string exists in `DevtoolsStringsEn` and `DevtoolsStringsId`.
- Rules live in memory only; nothing is persisted across restarts.
- Code is formatted at `--page-width=100`; `flutter analyze --fatal-infos` must stay clean.

## Review Focus

- **A pattern without `*` must match the whole path, not a prefix.** `*/users` must not fire on `/users-admin`; a tester who names one endpoint means that one.
- **Regex metacharacters are literal.** A pattern containing `.`, `+`, `(` or `?` must match those characters, not act as a regex, or a plausible pattern silently matches the wrong things. Covered in Task 1.
- **An empty or blank pattern must match nothing**, never everything. A half-typed rule must not take over the app. Covered in Task 1.
- **A matching rule stops the search even when it simulates nothing.** "Let this one endpoint through while everything else fails" is the common case; falling through to the global rule would break it. Covered in Task 3.
- **Host matching ignores case and ignores the port.** `API.Foo.com` and `foo.com:8080` are the same endpoint to a tester moving between environments. Covered in Task 1.

---

### Task 1: The matcher

**Files:**
- Create: `lib/src/network/sim/sim_endpoint.dart`
- Test: `test/network_sim_matcher_test.dart`

**Interfaces:**
- Produces: `class SimMatcher { const SimMatcher({this.method = '*', this.pattern = ''}); final String method; final String pattern; bool matches(Uri uri, String requestMethod); static String patternFor(Uri uri); }`
- Produces: `class SimEndpointRule { const SimEndpointRule({required this.matcher, this.rules = const SimRules(), this.enabled = true}); final SimMatcher matcher; final SimRules rules; final bool enabled; SimEndpointRule copyWith({SimMatcher? matcher, SimRules? rules, bool? enabled}); }` — both with `==` and `hashCode`.

- [ ] **Step 1: Write the failing tests** in `test/network_sim_matcher_test.dart`

```dart
test('a pattern without a wildcard matches the whole path', () {
  const m = SimMatcher(pattern: 'a.co/users');
  expect(m.matches(Uri.parse('https://a.co/users'), 'GET'), isTrue);
  expect(m.matches(Uri.parse('https://a.co/users-admin'), 'GET'), isFalse);
});

test('* spans any run of characters, slashes included', () {
  const m = SimMatcher(pattern: '*/api/users/*');
  expect(m.matches(Uri.parse('https://a.co/api/users/42'), 'GET'), isTrue);
  expect(m.matches(Uri.parse('https://a.co/v2/api/users/42/roles'), 'GET'), isTrue);
  expect(m.matches(Uri.parse('https://a.co/api/orders/42'), 'GET'), isFalse);
});

test('the query string and the port are not part of the match', () {
  const m = SimMatcher(pattern: 'a.co/users');
  expect(m.matches(Uri.parse('https://a.co:8080/users?page=2'), 'GET'), isTrue);
});

test('host and path match regardless of case', () {
  const m = SimMatcher(pattern: 'API.Foo.com/Users');
  expect(m.matches(Uri.parse('https://api.foo.com/users'), 'GET'), isTrue);
});

test('the method narrows the match, * accepts any', () {
  const post = SimMatcher(method: 'POST', pattern: '*/checkout');
  expect(post.matches(Uri.parse('https://a.co/checkout'), 'POST'), isTrue);
  expect(post.matches(Uri.parse('https://a.co/checkout'), 'GET'), isFalse);
  expect(post.matches(Uri.parse('https://a.co/checkout'), 'post'), isTrue);
  const any = SimMatcher(pattern: '*/checkout');
  expect(any.matches(Uri.parse('https://a.co/checkout'), 'DELETE'), isTrue);
});

test('regex metacharacters are literal', () {
  const m = SimMatcher(pattern: 'a.co/v1+beta/(x)');
  expect(m.matches(Uri.parse('https://a.co/v1+beta/(x)'), 'GET'), isTrue);
  expect(m.matches(Uri.parse('https://axco/v1beta/x'), 'GET'), isFalse);
});

test('a blank pattern matches nothing, never everything', () {
  for (final p in <String>['', '   ']) {
    expect(SimMatcher(pattern: p).matches(Uri.parse('https://a.co/x'), 'GET'), isFalse);
  }
});

test('patternFor turns a request into a starting pattern', () {
  expect(SimMatcher.patternFor(Uri.parse('https://a.co:8080/api/users/42?x=1')),
      'a.co/api/users/42');
});
```

- [ ] **Step 2: Run them and watch them fail**

Run: `flutter test test/network_sim_matcher_test.dart`
Expected: FAIL, `SimMatcher` undefined.

- [ ] **Step 3: Implement `SimMatcher` and `SimEndpointRule` in `lib/src/network/sim/sim_endpoint.dart`**

`matches` compares against `'${uri.host}${uri.path}'`, lower-cased. Build the test by escaping the pattern with `RegExp.escape`, replacing the escaped `*` with `.*`, and anchoring both ends — so metacharacters stay literal and a wildcard-free pattern is exact. A pattern that is empty after `trim()` returns false before anything else. `method` matches case-insensitively, `*` accepts any.

- [ ] **Step 4: Run them and watch them pass**

Run: `flutter test test/network_sim_matcher_test.dart`
Expected: PASS.

- [ ] **Step 5: Export and commit**

Add `SimMatcher` and `SimEndpointRule` to the `sim_endpoint.dart` export in `lib/flutter_devtools_kit.dart`, with a `show` clause like its neighbours.

```bash
git add lib/src/network/sim/sim_endpoint.dart lib/flutter_devtools_kit.dart test/network_sim_matcher_test.dart
git commit -m "feat(sim): endpoint matcher"
```

---

### Task 2: Carry the matched pattern onto the record

**Files:**
- Modify: `lib/src/network/sim/sim_plan.dart`
- Modify: `lib/src/network/sim/ui/sim_pills.dart`
- Modify: `lib/src/core/devtools_strings.dart`
- Test: `test/network_sim_test.dart`

**Interfaces:**
- Consumes: Task 1's `SimMatcher`.
- Produces: `SimPlan` and `NetworkSimulation` each gain `final String? pattern;` as a named optional. `SimPlan.record` passes it through. `SimPills.labels` appends one more pill when it is non-null.

- [ ] **Step 1: Write the failing tests** in `test/network_sim_test.dart`

```dart
test('the record says which pattern matched', () {
  const plan = SimPlan(delay: Duration.zero, outcome: SimOutcome.mock, pattern: '*/users');
  expect(plan.record.pattern, '*/users');
});

test('a global rule leaves the pattern null', () {
  const plan = SimPlan(delay: Duration.zero, outcome: SimOutcome.mock);
  expect(plan.record.pattern, isNull);
});
```

- [ ] **Step 2: Run and watch them fail.** Run: `flutter test test/network_sim_test.dart`

- [ ] **Step 3: Add the field** to `SimPlan` and `NetworkSimulation`, thread it through `SimPlan.record`, and extend `SimPills.labels` to add `'${s.simBadge} ${s.simMatched(pattern)}'` when `sim.pattern != null`. Add `String simMatched(String pattern)` to the abstract strings class and both locales: English `'matched $pattern'`, Indonesian `'cocok $pattern'`.

- [ ] **Step 4: Run and watch them pass.** Run: `flutter test test/network_sim_test.dart test/strings_test.dart`

- [ ] **Step 5: Commit**

```bash
git add lib/src/network/sim lib/src/core/devtools_strings.dart test/network_sim_test.dart
git commit -m "feat(sim): record which pattern simulated a request"
```

---

### Task 3: The store holds a list and matches it

**Files:**
- Modify: `lib/src/network/sim/network_sim_store.dart`
- Test: `test/network_sim_test.dart`

**Interfaces:**
- Consumes: Task 1's `SimEndpointRule`, Task 2's `SimPlan.pattern`.
- Produces on `NetworkSimStore`: `List<SimEndpointRule> get endpointRules` (unmodifiable); `void addEndpointRule(SimEndpointRule rule)`; `void updateEndpointRule(int index, SimEndpointRule rule)`; `void removeEndpointRule(int index)`; `void moveEndpointRule(int from, int to)`. Each notifies listeners. `rulesFor` keeps its signature.

- [ ] **Step 1: Write the failing tests** in `test/network_sim_test.dart`

```dart
test('the first matching rule wins and the rest are not consulted', () {
  final s = NetworkSimStore()..setEnabled(true);
  s.addEndpointRule(SimEndpointRule(
    matcher: const SimMatcher(pattern: '*/users'),
    rules: const SimRules(mock: SimMockRule(enabled: true, statusCode: 201)),
  ));
  s.addEndpointRule(SimEndpointRule(
    matcher: const SimMatcher(pattern: '*/users'),
    rules: const SimRules(mock: SimMockRule(enabled: true, statusCode: 500)),
  ));
  expect(s.plan(Uri.parse('https://a.co/users'), 'GET')!.statusCode, 201);
});

test('a rule that simulates nothing still stops the search', () {
  // "let this one through while everything else fails"
  final s = NetworkSimStore()..setEnabled(true);
  s.update(const SimRules(offline: true));
  s.addEndpointRule(SimEndpointRule(matcher: const SimMatcher(pattern: '*/health')));
  expect(s.plan(Uri.parse('https://a.co/health'), 'GET'), isNull);
  expect(s.plan(Uri.parse('https://a.co/other'), 'GET')!.outcome, SimOutcome.offline);
});

test('a disabled rule is skipped', () {
  final s = NetworkSimStore()..setEnabled(true);
  s.addEndpointRule(SimEndpointRule(
    matcher: const SimMatcher(pattern: '*/users'),
    rules: const SimRules(mock: SimMockRule(enabled: true)),
    enabled: false,
  ));
  expect(s.plan(Uri.parse('https://a.co/users'), 'GET'), isNull);
});

test('no rule matching falls back to the global rules', () {
  final s = NetworkSimStore()..setEnabled(true);
  s.update(const SimRules(offline: true));
  s.addEndpointRule(SimEndpointRule(matcher: const SimMatcher(pattern: '*/users')));
  expect(s.plan(Uri.parse('https://a.co/orders'), 'GET')!.outcome, SimOutcome.offline);
});

test('the plan carries the pattern that matched, and null for the global rule', () {
  final s = NetworkSimStore()..setEnabled(true);
  s.update(const SimRules(offline: true));
  s.addEndpointRule(SimEndpointRule(
    matcher: const SimMatcher(pattern: '*/users'),
    rules: const SimRules(mock: SimMockRule(enabled: true)),
  ));
  expect(s.plan(Uri.parse('https://a.co/users'), 'GET')!.pattern, '*/users');
  expect(s.plan(Uri.parse('https://a.co/orders'), 'GET')!.pattern, isNull);
});

test('rules can be reordered, which changes which one wins', () {
  final s = NetworkSimStore()..setEnabled(true);
  s.addEndpointRule(SimEndpointRule(
    matcher: const SimMatcher(pattern: '*/users'),
    rules: const SimRules(mock: SimMockRule(enabled: true, statusCode: 201)),
  ));
  s.addEndpointRule(SimEndpointRule(
    matcher: const SimMatcher(pattern: '*/users'),
    rules: const SimRules(mock: SimMockRule(enabled: true, statusCode: 500)),
  ));
  s.moveEndpointRule(1, 0);
  expect(s.plan(Uri.parse('https://a.co/users'), 'GET')!.statusCode, 500);
});

test('reset clears the endpoint rules too', () {
  final s = NetworkSimStore()..setEnabled(true);
  s.addEndpointRule(SimEndpointRule(matcher: const SimMatcher(pattern: '*/x')));
  s.reset();
  expect(s.endpointRules, isEmpty);
});
```

- [ ] **Step 2: Run and watch them fail.** Run: `flutter test test/network_sim_test.dart`

- [ ] **Step 3: Implement.** Hold `final List<SimEndpointRule> _endpoints = []`. `rulesFor` returns the `rules` of the first enabled rule whose matcher matches, else `_rules`. Because `plan()` currently returns null when `!r.anyActive`, the "stops the search" case falls out — but `plan()` must learn which pattern matched so it can set `SimPlan.pattern`, so give the store a private `(SimRules, String?) _resolve(Uri, String)` that `plan()` uses while `rulesFor` stays the public seam. Extend `reset()` to clear the list.

- [ ] **Step 4: Run and watch them pass.** Run: `flutter test test/network_sim_test.dart`

- [ ] **Step 5: Commit**

```bash
git add lib/src/network/sim/network_sim_store.dart test/network_sim_test.dart
git commit -m "feat(sim): match rules per endpoint, first match wins"
```

---

### Task 4: The rule editor

**Files:**
- Create: `lib/src/network/sim/ui/sim_rule_editor.dart`
- Modify: `lib/src/core/devtools_strings.dart`
- Test: `test/network_sim_page_test.dart`

**Interfaces:**
- Consumes: Tasks 1 and 3.
- Produces: `Future<SimEndpointRule?> showSimRuleEditor(BuildContext context, {SimEndpointRule? initial, String? suggestedPattern, String? suggestedMethod})` — a dialog returning the edited rule, or null when cancelled.

The editor reuses the effect chooser the Simulation page already has: method field, pattern field, then the same "let it through / fail the connection / answer with a response" controls operating on the rule's own `SimRules`.

- [ ] **Step 1: Write the failing test** in `test/network_sim_page_test.dart`

```dart
testWidgets('the editor returns a rule built from what was typed', (tester) async {
  // open it with a suggested pattern, type a method, choose "respond", save
  // expect the returned rule's matcher.pattern, matcher.method and
  // rules.effect == SimEffect.respond
});
```

Keys: `devtools_sim_rule_pattern`, `devtools_sim_rule_method`, `devtools_sim_rule_save`, `devtools_sim_rule_cancel`.

- [ ] **Step 2: Run and watch it fail.** Run: `flutter test test/network_sim_page_test.dart`

- [ ] **Step 3: Implement the dialog.** Strings needed, in both locales: `simRulePattern` (`'URL pattern'` / `'Pola URL'`), `simRuleMethod` (`'Method'` / `'Method'`), `simRulePatternHint` (`'* matches anything. Query and port are ignored.'` / `'* cocok apa saja. Query dan port diabaikan.'`), `simRuleSave`, `simRuleCancel`, `simRuleTitle`. Saving is disabled while the pattern is blank after `trim()`.

- [ ] **Step 4: Run and watch it pass.** Run: `flutter test test/network_sim_page_test.dart`

- [ ] **Step 5: Commit**

```bash
git add lib/src/network/sim/ui/sim_rule_editor.dart lib/src/core/devtools_strings.dart test/network_sim_page_test.dart
git commit -m "feat(sim): endpoint rule editor"
```

---

### Task 5: The rule list on the Simulation page

**Files:**
- Modify: `lib/src/network/sim/ui/network_sim_tab.dart`
- Modify: `lib/src/core/devtools_strings.dart`
- Test: `test/network_sim_page_test.dart`

**Interfaces:** Consumes Tasks 3 and 4.

A section above the global effect chooser: one row per rule showing `method pattern` and a one-line summary of what it does, with an enable switch, tap to edit, and a way to reorder and delete. Below it, the existing global controls, under a heading saying they apply to everything else.

- [ ] **Step 1: Write the failing tests** in `test/network_sim_page_test.dart`

```dart
testWidgets('a rule can be added, toggled off and deleted from the page', (tester) async {
  // tap devtools_sim_add_rule, fill the editor, save
  // expect store.endpointRules.length == 1 and the row showing the pattern
  // tap devtools_sim_rule_switch_0 -> expect endpointRules.first.enabled isFalse
  // tap devtools_sim_rule_delete_0 -> expect endpointRules isEmpty
});

testWidgets('the global section says it applies to everything else', (tester) async {
  // with one rule present, expect find.text(s.simGlobalHint) findsOneWidget
});
```

- [ ] **Step 2: Run and watch them fail.** Run: `flutter test test/network_sim_page_test.dart`

- [ ] **Step 3: Implement.** Keys: `devtools_sim_add_rule`, `devtools_sim_rule_row_<i>`, `devtools_sim_rule_switch_<i>`, `devtools_sim_rule_delete_<i>`, `devtools_sim_rule_up_<i>`, `devtools_sim_rule_down_<i>`. Reordering uses up/down buttons, not drag: they are reliable to tap and to test. New strings in both locales: `simRulesTitle` (`'Endpoint rules'` / `'Aturan per endpoint'`), `simRulesEmpty` (`'No endpoint rules. The settings below apply to every request.'` / `'Belum ada aturan per endpoint. Setelan di bawah berlaku untuk semua request.'`), `simAddRule` (`'Add rule'` / `'Tambah aturan'`), `simGlobalTitle` (`'Everything else'` / `'Selain itu'`), `simGlobalHint` (`'Used when no rule above matches.'` / `'Dipakai kalau tidak ada aturan di atas yang cocok.'`). A new rule starts enabled.

- [ ] **Step 4: Run and watch them pass.** Run: `flutter test test/network_sim_page_test.dart`

- [ ] **Step 5: Commit**

```bash
git add lib/src/network/sim/ui/network_sim_tab.dart lib/src/core/devtools_strings.dart test/network_sim_page_test.dart
git commit -m "feat(sim): manage endpoint rules on the Simulation page"
```

---

### Task 6: Create a rule from a request

**Files:**
- Modify: `lib/src/network/ui/network_detail_page.dart`
- Modify: `lib/src/core/devtools_strings.dart`
- Test: `test/network_sim_page_test.dart`

**Interfaces:** Consumes Tasks 1, 3 and 4.

The design put this action on the Network row, but rows only carry `onTap` (open detail). It goes in the detail page's app bar instead, beside Copy cURL and Copy URL — where per-request actions already live.

- [ ] **Step 1: Write the failing test** in `test/network_sim_page_test.dart`

```dart
testWidgets('the detail page opens the editor filled in from the request', (tester) async {
  // open NetworkDetailPage for a GET https://a.co/api/users/42?x=1 entry
  // tap devtools_network_simulate
  // expect the pattern field to hold 'a.co/api/users/42' and the method 'GET'
  // save -> expect store.sim.endpointRules.single.matcher.pattern
});
```

- [ ] **Step 2: Run and watch it fail.** Run: `flutter test test/network_sim_page_test.dart`

- [ ] **Step 3: Implement.** A `DevtoolsIconButton` keyed `devtools_network_simulate` with `Icons.network_check`, calling `showSimRuleEditor` with `suggestedPattern: SimMatcher.patternFor(entry.uri)` and `suggestedMethod: entry.method`, then `store.sim.addEndpointRule` on a non-null result. String `simSimulateThis` (`'Simulate this endpoint'` / `'Simulasikan endpoint ini'`).

- [ ] **Step 4: Run and watch it pass.** Run: `flutter test test/network_sim_page_test.dart`

- [ ] **Step 5: Full verification and commit**

Run: `dart format --output=none --set-exit-if-changed --page-width=100 .`, `flutter analyze --fatal-infos`, `flutter test`.

```bash
git add lib/src/network lib/src/core/devtools_strings.dart test
git commit -m "feat(network): simulate an endpoint straight from a request"
```

---

### Task 7: Document it

**Files:**
- Modify: `README.md`
- Modify: `CHANGELOG.md`

- [ ] **Step 1: Add a "Per-endpoint rules" subsection** under Network Simulation in `README.md`: the pattern syntax with the three examples from the spec, first-match-wins, the fallback to the global rules, and that rules are not persisted.

- [ ] **Step 2: Add a `## 0.3.0` section** at the top of `CHANGELOG.md` describing the feature and noting that `SimRules`, `SimErrorKind` and `NetworkSimStore.rules` are unchanged. Bump `version:` in `pubspec.yaml` to `0.3.0`.

- [ ] **Step 3: Verify and commit**

Run: `flutter analyze --fatal-infos && flutter test`

```bash
git add README.md CHANGELOG.md pubspec.yaml
git commit -m "docs: per-endpoint simulation"
```
