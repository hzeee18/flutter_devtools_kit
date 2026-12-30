# Xray ancestor anchoring + release gate — design

## Intent

Two defects reported from real use in an app that combines a design-system
package with i18n (slang).

1. `pick on device -> export -> xray_generate --selection` never succeeds for a
   widget the design system built: the export carries `file: null`, and the
   `screen+type+label` fallback needs the label as a string literal, which an
   i18n app never has.
2. `allowInRelease` has no effect unless `enabled: true` is also passed, so the
   `--release` build QA actually installs has the kit switched off.

## Goals

- A widget tapped inside a package component reports a location the CLI can use.
- A widget that genuinely cannot be generated says so while picking, not later
  in the CLI.
- `allowInRelease` alone is enough to run in a release build.

## Non-goals

- Matching by `screen + type + index` (see Approaches).
- Naming identifiers. Consumers take names from their own ticket table; the kit
  only suggests, and a hand-typed id is already supported (`withCustomId`).
- Any behaviour change outside these two defects.

## Constraints

- No new dependency, no analyzer.
- Flutter 3.47.8, `dart analyze --fatal-infos` clean, whole suite green.
- The export format (`XrayPick`) stays at version 1.

## What the investigation changed

- The scanner already anchors, but downward: `_childAnchor`
  (`xray_scanner.dart:534`) walks *into* `{GestureDetector, InkWell}` looking for
  a local widget. In the reported case everything below is built by the package
  too, so it finds nothing. `_anchorBubbles` (`xray_scanner.dart:555`) already
  walks *upward* with a 4-hop cap, but only for tooltip bubbles. This change
  generalises an existing pattern rather than introducing one.
- `XraySourceParser.parse` in selection mode (`onlyTypes`) accepts any
  identifier, so injecting into `AppButton(...)` works end to end. The identifier
  lands on the call site — `Semantics(identifier:)` wraps the component from
  outside, or `key:` attaches to it. Both are usable by Appium / Patrol.
- `config.customTargetWidgets` (`xray_scanner.dart:316`) already promotes a
  design-system type to a first-class target, which gives a better node than any
  anchor: its own real location, label and index. That is the recommended
  workflow; anchoring is what makes the default behaviour correct for components
  nobody registered.
- `frameworkInternal` is computed (`xray_scanner.dart:651`) and the `injectable`
  getter exists, but no list row ever shows either. Defect 2 is mostly wiring up
  state that is already there.

## Approaches

**Defect 1, how wide the upward walk goes**

- *A. Only `GestureDetector` / `InkWell`.* Fixes the reported button; leaves
  every other package component broken.
- *B. Any target-mode widget with no local location.* **Chosen.** Catches
  design-system components generally. Restricted to target mode: in
  "all widgets" mode dozens of framework widgets would anchor onto the same
  local ancestor, flooding the badge layer and making the CLI ambiguous.
- *C. Any widget in any mode.* Rejected for that flooding.

**Defect 1, `screen + type + index` fallback (priority 3 as reported)**

Rejected. `anchorType` already overrides `widgetType` in `toPick()`
(`xray_models.dart:176`) while `index` keeps being counted per the original type
(`xray_scanner.dart:189`), so an entry can read `widgetType: AppButton, index: 3`
where 3 counted `GestureDetector`s. Index matching over that data is not merely
fragile, it targets the wrong call. For an identifier tool a silent wrong
injection costs more than a clear failure. Instead the CLI's `notFound` message
names the real cause.

**Defect 2, which flag wins**

- *A. `allowInRelease` overrides a false `enabled`.* Makes the documented master
  switch not a master switch.
- *B. Drop `kReleaseMode` from the `enabled` default.* **Chosen.** Release
  gating already lives in `Devtools.isActive`; today there are two layers of it
  and the outer one is silent. Removing the outer layer leaves `allowInRelease`
  as the single release switch. Release without `allowInRelease` still returns
  false, and callers passing `enabled` explicitly are unaffected — the only
  behaviour that changes is the broken case.
- *C. Document that both are required.* Leaves the trap in place.

Note: `Devtools._isRelease` reads `debugReleaseModeOverride ?? kReleaseMode`, a
mutable static — it is not a const gate and no branch is dropped at compile
time. Production safety comes from the runtime check, not from tree shaking.

## Design

**Ancestor anchoring.** In `XrayScanner.emit`, when a target has no local
creation location and `_childAnchor` found nothing, walk `visitAncestorElements`
up to 12 hops and take the first element with a local creation location whose
normalized type is public (not `_`-prefixed); private local types are skipped
and the walk continues. Record it as `source` plus `anchorType`, the fields the
existing tooltip anchoring already uses, so `toPick()`, the export and the CLI
need no change. `_childAnchor` keeps priority: a widget the app wrote *inside*
the component is more precise than the component itself.

12 hops rather than the bubbles' 4 because design-system components nest several
package-built widgets between the control and the component's own constructor.

**Behaviour change.** A pick's `widgetType` becomes the local ancestor's type
(`AppButton`) instead of the tapped widget's (`GestureDetector`). Selection files
exported before this change are unaffected — they already carry a null location
and fail the same way. Changelog records it as a behaviour change.

**Not generatable, said early.** `XrayNode` gains `canGenerate`: injectable, and
either it has a source location or it already has an id. The Xray list row shows
a hint for a node that fails it, and the selection bar warns with a count when
the current selection contains such entries. Two new strings, en + id.

**CLI message.** When a labelled entry has no location and nothing matched, the
`notFound` reason adds that the label may be built at runtime (i18n) rather than
written as a literal, and suggests picking a widget the project created or
re-exporting from a debug build.

**Release gate.** `FlutterDevtoolsKit.enabled` defaults to `true`.

## Tests

Flutter's own Material widgets stand in for the design system: the `InkWell`
inside an `ElevatedButton` written in the test file has its creation location in
`packages/flutter/`, which `_isThirdParty` already rejects — the same shape as a
`GestureDetector` inside `AppButton`.

1. Package widget with a local ancestor anchors to it, reporting the ancestor's
   type and the test file's location.
2. Package widget with no local ancestor inside the hop cap reports no location
   and fails `canGenerate`.
3. A labelled entry with no location and a non-literal label gets a `notFound`
   reason naming the runtime-label cause.
4. Release mode, default `enabled`, `allowInRelease: true` -> active.
