# Per-endpoint network simulation

## Intent

Today Network Simulation is all-or-nothing: switch it on and *every* request is
delayed, failed or mocked. That makes it useful for "how does the app behave
offline" and useless for the more common QA need: **make this one endpoint fail
(or return this body) while the rest of the app keeps working.**

Without it, mocking a single checkout call means breaking login, profile and
everything else at the same time, so the tester cannot even reach the screen
under test.

## Goals

- Target rules at one endpoint, chosen on the device, without a rebuild.
- Reach it from where the problem is seen: a row in the Network inspector can
  become a rule with its URL already filled in.
- Keep the existing global behaviour working exactly as it does now.

## Non-goals

- **Surviving a restart.** Rules stay in memory, as they are today. Persistence
  needs a storage decision this change should not drag in.
- **Matching on request bodies or headers.** Method and URL only.
- **Scripted sequences** ("fail twice, then succeed").

## Anti-goals

Things that would make this a failure even if it worked:

- A tester cannot tell *why* a request was simulated. If several rules can
  match, the one that fired must be identifiable.
- Existing users of `NetworkSimStore.rules` break. The package is published
  (0.2.0), so the current API has to keep working.
- Typing a pattern on a phone keyboard is so fiddly that people give up.

## Constraints

- No new dependency (the package deliberately has none for this).
- `SimRuleSource.rulesFor(Uri uri, String method)` already receives what is
  needed; `NetworkSimStore.rulesFor` currently ignores both arguments
  (`network_sim_store.dart:82`). The seam exists and was planned for
  (`sim_rules.dart:153`).
- Rules apply to Dio, `package:http` and `dart:io` through the same path, so
  matching must live in the store, not in any one client adapter.

## Approaches

**A. Global rules plus an exemption list.** Keep one rule set; let the user list
endpoints it must *not* apply to. Rejected: it inverts the common case. The
tester wants one endpoint affected, not all-but-three.

**B. A list of rules, each behind a pattern matcher. (chosen)** `rulesFor` walks
the list and returns the first match. The current global rule becomes the last
entry, matching everything. Matches the architecture already sketched in the
code, keeps today's behaviour as a special case, and scales to several
endpoints at once.

**C. Regex matchers.** More expressive than B, same plumbing. Rejected for the
input method: regex on a phone keyboard is error-prone, and a wrong pattern
fails silently (it simply never matches), which is the worst failure mode here.

## How it works

**Matching.** A pattern is matched against `host + path` of the request URL —
no scheme, no query string — plus an HTTP method. `*` stands for any run of
characters, `/` included. The method may be `*` for any.

```
GET  */api/users/*        matches GET https://a.co/api/users/42?x=1
*    api.foo.com/*        matches every method on that host
POST */checkout           matches only the exact path
```

**Order.** Rules are tried top to bottom; the first match wins and no later rule
is consulted. The user can reorder them.

**Backwards compatibility.** The existing global rule set stays reachable as
`NetworkSimStore.rules` and behaves as a final catch-all entry, so an app that
sets it today sees no change.

**Provenance.** A simulated response already carries a SIM pill in the Network
inspector. It gains the pattern that matched, so a tester can see *which* rule
fired rather than guessing.

**Creating a rule from a request.** Each row in the Network inspector gets a
"Simulate this endpoint" action that opens the rule editor with the method and a
pattern derived from that URL (host + path, query dropped) already filled in.
This is the primary way rules are expected to be created; typing one from
scratch is the fallback.

## Left to the builder

- Where the rule list lives on the Simulation page, and how reordering is
  expressed (drag handles vs up/down buttons).
- Whether a new rule starts enabled or disabled.
- Exact wording of the new strings, in both English and Indonesian.

## Settled during review (my calls, not discussed)

- **The master switch still rules.** With simulation off, no rule fires,
  per-endpoint or not. It stays the single "stop interfering" control.
- **Matching ignores case**, on host and path alike. A tester who types
  `*/API/Users` means the same endpoint.
- **No match means no simulation.** The request goes out untouched.
- **Patterns match `host + path` only.** The port and the query string are not
  part of the match, so a rule keeps working against a different environment
  (`:8080`) or a changing query.
