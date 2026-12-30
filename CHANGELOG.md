# Changelog

## 0.5.0 - 2026-12-30

Two defects reported from real use in an app that combines a design-system
package with i18n.

- **`allowInRelease` now works on its own.** `FlutterDevtoolsKit.enabled`
  defaulted to `!kReleaseMode`, and the release check returns early on a false
  `enabled`, so a `--release` build had the kit switched off before
  `allowInRelease` was ever read — the kit disabled itself in exactly the QA
  build it was meant to run in. There were two layers of release gating and the
  outer one was silent; the outer one is gone. `allowInRelease` (on the wrapper
  or in `DevtoolsConfig`) is the only release switch now.

  **API change:** `FlutterDevtoolsKit.enabled` is now `bool?`, null meaning
  "not specified". Passing `enabled:` still works; only code that *reads*
  `kit.enabled` needs updating. Remove `enabled: !kReleaseMode` from your
  wrapper — that is the pattern that caused this, and the README no longer
  shows it.

- **A control a package built now anchors on the widget the app wrote.**
  Picking a button inside a design-system component exported `file: null`,
  because the creation location belongs to the package and is discarded. The
  `screen + type + label` fallback then needs the label as a string literal,
  which an app that translates its labels never has — so "pick on device →
  export → `xray_generate --selection`" could not succeed at all for such a
  widget, and only said so at the end, in the CLI.

  The scanner now walks up from a control with no app location to the nearest
  widget the app itself wrote and reports that call site, the way tooltip
  bubbles have always been anchored. What counts as "the component" is decided
  by size, not by distance: an ancestor up to 6x the control's area is the
  component that owns it, anything larger is the page around it. Measured, a
  design-system button is 1.0x to 1.26x its control at 12 to 24 ancestors,
  while a control that is merely one part of a bigger widget sits at 19.6x (a
  `Stepper`'s own button) or 187x (a date-picker cell against the whole app) -
  and 24 hops falls between the two, so no distance threshold separates them.
  Distance remains only as a loop bound, and has to be generous: Flutter's own
  Material / Ink plumbing already costs about 20 ancestors before a design
  system's own wrappers are counted.

  **Behaviour change:** such an entry's `widgetType` is now the component
  (`AppButton`) rather than the tapped widget (`GestureDetector`), and the id is
  injected at the component's call site. Selection files exported before this
  change are unaffected: they already carried no location.

  The suggested id follows the anchor too. It was built from the tapped
  widget's type while the export already used the anchor's, so a pick could be
  called `login_page_gesture_detector_...` for something injected into
  `AppButton` - a name that promises the wrong widget to whoever reads it later.
  This also corrects the anchoring that was already there: a legacy
  `BottomNavigationBar` tile is now suggested as `screen_icon_bottom_home`
  rather than `screen_gesture_detector_bottom_home`, because the id lands on
  that `Icon(...)`. Ids already written into source are untouched.

  Consider registering your design system's components in
  `XrayConfig.customTargetWidgets` as well. A registered component is listed in
  its own right, with its own location, label and index, which is a better
  entry than any anchor — anchoring is what makes the default right for
  components nobody registered.

- **Widgets that cannot be generated say so while you pick them.** The export
  bar warns how many of the selected entries have no source location, and a
  framework-built row with no accessibility label is no longer silent.
  `XrayNode.canGenerate` is the programmatic form of the same question.

- When a labelled entry has no location and nothing matched, the CLI's
  `[NOT FOUND]` line now names the likely cause — a label built at runtime is
  never a literal — instead of only reporting the literal as missing.

- Pinned Flutter 3.47.8 in `.fvmrc`. The project had no pin and inherited one
  from the developer's home directory, so local runs could silently use a
  different SDK than the version CI pins.

## 0.4.1 - 2026-12-30

- **Credentials in request and response bodies are masked.** Only headers were
  masked before, so a token endpoint — which carries its secret in the body —
  recorded it in the clear, and the inspector offers copy and cURL export. In
  JSON and form-encoded bodies, values of credential keys (`token`,
  `access_token`, `refresh_token`, `password`, `client_secret`, `api_key` and
  others) are now replaced with the mask value. Masking happens where the body
  is stored, so the detail page, copy, cURL and the crash report all read the
  masked value. Configurable through `NetworkConfig.maskSensitiveBody` and
  `sensitiveBodyKeys`; `BodyMask` is exported.

  Not covered, and now stated in the README: bodies that are neither JSON nor
  form-encoded are kept as they are, and credentials in a URL are not masked.
  Use `NetworkConfig.ignoreUrl` for endpoints that must not be recorded at all.

- README gained a "What is captured, and what is hidden" section, including
  that `captureDartIo` installs a global `HttpOverrides` by default.

## 0.4.0 - 2026-12-30

- **Packet loss.** A share of requests is dropped at random while the rest go
  on as chosen — every other effect is all-or-nothing, and a weak signal is
  not. Dropped requests fail as a connection timeout, because the request never
  reached the server. It stacks on the chosen effect rather than replacing it,
  so "30% lost, the rest mocked" is expressible, and it works per endpoint like
  any other rule. The page reports what was really dropped, of how many drawn:
  a random effect has to say what happened, not only what was asked for.
  (`SimLossRule`, `NetworkSimStore.lossRate`.)

  The draw runs once per request, in `NetworkSimStore.lossDraw`, called by the
  layer that owns the request's entry. `NetworkSimStore.plan` stays a pure
  function of the rules, because both Dio and `dart:io` ask it for the same
  request and a draw must not be asked twice.

## 0.3.0 - 2026-12-30

- **Per-endpoint simulation.** Rules can target one endpoint instead of every
  request. A pattern starting with `/` matches that path on any host; any other
  pattern matches `host + path`. `*` is the only wildcard, and the scheme, port
  and query string are not part of the match. Rules are tried in order
  and the first match wins, including when it simulates nothing — which is how
  one endpoint is let through while the rest fail. With no match, the global
  rules apply as before. A simulated response names the pattern that claimed it
  in its SIM pill. Rules are created from a request in **Network** via
  **Simulate this endpoint**, with the pattern filled in, or by hand on the
  Simulation page. The method is chosen from chips, so `GET /users` and
  `POST /users` can be given different rules. They are not persisted across
  restarts.
- **The Simulation page asks one question instead of offering four switches.**
  Offline, Force error and Mock response were resolved in a fixed order, so two
  of them armed meant one was silently ignored; a forced status and a mock were
  also the same thing. The page now offers one choice — let it through, fail the
  connection, answer with a response — with the failure kinds as a second pick.
  Delay stays separate and says so when an offline request would discard it.
- Delay presets are named network types — 2G, Edge, Slow 3G, 3G, 4G, Wi-Fi —
  each with jitter, instead of two profiles and two raw millisecond values.
  `SimDelayRule.ms500` and `.s2` still exist for apps that set them.
- The banner no longer claims requests are being altered when the master switch
  is on but nothing applies.
- **Build Information on the Logs page.** Build mode, platform, OS and Dart
  version and locale — plus anything the app supplies through
  `LogsConfig.extraReportInfo`, such as its version, flavor or the signed-in
  tester — are now on screen instead of only inside a copied crash report.
  Collapsed by default, with a one-line summary, and copyable. The panel and
  the report read the same map (`DevtoolsLogger.buildInfo`), so they cannot
  drift apart. No new dependency: the app passes what only it knows.
- Logs: an entry clipped by line wrapping can now always be expanded. The
  affordance used to be guessed from the character count, so a short message
  that wrapped past three lines was cut with no way to open it.
- **Backspace works in every devtools text field.** The kit mounts above
  `MaterialApp` with its own `Overlay` and `Navigator`, so nothing inside it
  inherited the shortcuts and actions `WidgetsApp` installs. Typing arrived
  through the IME and worked; Backspace is a key event, had no Action bound to
  it, and silently did nothing — in search fields, the Xray Custom ID and
  Naming dialogs, and the simulation rule editor alike. The HUD now re-installs
  `WidgetsApp.defaultShortcuts`, `DefaultTextEditingShortcuts` and
  `WidgetsApp.defaultActions`.
- Xray: the locate highlight keeps pulsing instead of freezing after its entry
  animation,.
- Xray: the radial menu steps away from a screen edge while open, so six items
  sit on a full ring (~72px) instead of a wide arc (~139px).

### Behaviour changes

- A forced status (`SimErrorKind.status`) is folded into `mock` when rules
  arrive through `update`, `configure` or `DevtoolsConfig.networkSim`. The
  status and body served are unchanged, but the request is now recorded as
  `SimOutcome.mock` rather than `SimOutcome.status`, so its SIM pill reads
  "mocked 503". One representation means the page cannot show one thing while
  another fires.
- Rules reaching the store are normalised to a single armed effect, in the
  order `plan()` already resolved them. Setting, say, `offline` and `mock`
  together no longer leaves `mock` looking armed while offline runs.

### Breaking for custom strings

`DevtoolsStrings` is abstract, and this release adds members to it. An app
passing its own implementation to `DevtoolsStrings.resolve(custom: ...)` must
implement them to compile. `DevtoolsStringsEn` and `DevtoolsStringsId` already
have them.

`SimRules`, `SimErrorKind`, `SimMockRule`, `NetworkSimStore.rules` and
`SimRuleSource` keep their shapes and behaviour.

## 0.2.0 - 2026-12-30

- **Network Simulation** (6th tool, "Simulation" in the menu): global fault injection
  for QA. Master on/off, **Offline**, **Delay** (presets Slow 3G / 2G / 500 ms /
  2 s, custom value, optional jitter), **Force error** (connection / receive
  timeout, refused, no route, or status 400 / 401 / 403 / 404 / 429 / 500 / 502 /
  503 with optional body) and **Mock response** (JSON editor with validation,
  status, headers). Works for Dio, `package:http` and `dart:io` alike and fails
  with the transport's own types (`DioException` of the right
  `DioExceptionType`, `SocketException` / `TimeoutException`). Simulated requests
  are marked with a SIM pill in the Network list and detail. A green dot (same as
  Xray) shows on the menu item and the main button while it is on. Everything is
  off by default and a no-op when the kit is disabled. New API:
  `NetworkSimConfig` (`DevtoolsConfig.networkSim`), `Devtools.networkSim`,
  `NetworkSimStore`, `SimRules` and friends, `NetworkEntry.simulation`,
  `DevtoolsTool.simulation`. New strings (en + id).

- Xray: **show on screen.** A locate button on every inventory row and in the badge
  sheet dims the app and outlines the widget (id + type label). It is view-only
  and persistent (the app takes no taps, the outline settles and stays) until you
  leave with Back to Xray / Close. The bounds are re-resolved with one scan on
  entry; a widget scrolled out of view is scrolled into view first. Failure cases are
  explained, never drawn wrong: off screen, covered by a dialog/sheet/menu/other
  widget, gone (route changed), and scrolled out of a lazy list (with a
  "Scroll to it" action that scrolls back and highlights it).
  `XrayController.locate`, `scrollToAndLocate`, `clearLocate`, `XrayLocateStatus`.
- Xray: **rename an id on the device** (tap the id or the edit icon): snake_case,
  no spaces, no leading digit, live validation, clash warning, reset to suggested.
  The custom id survives rescans and navigation and is the exported `id`; the CLI
  injects it verbatim. `XrayIdRules`, `XrayController.setCustomId/resetCustomId`.
- Xray: **naming template** editable at runtime (Naming row on the Xray page, live
  preview, reset). Placeholders `{screen} {file} {widget} {label} {index}` are the
  same in `XrayConfig.namingTemplate` and the CLI `--template`; ids renamed by
  hand are never overwritten. `XrayConfig.copyWith`, `XrayNaming.placeholders`.
- Xray: **dialogs, sheets, menus, drawers, snackbars, banners, tooltips** are scanned
  and grouped by surface; widgets behind an open modal are marked covered and get
  no badge. New catalog entries (`PopupMenuItem`, `MenuItemButton`,
  `SnackBarAction`, `DropdownMenuItem`, `SimpleDialogOption`, ...). Real occlusion
  by hit testing (a `Container` painted over a button covers it). Badges are clipped
  to the visible part of the widget (scroll viewports, clips, app bars, status and
  gesture bars). Framework-built controls: the tooltip bubble is listed and maps to
  your `Tooltip(...)`; legacy `BottomNavigationBar` tiles map to the `Icon` you
  wrote in `BottomNavigationBarItem(icon: ...)`; date-picker cells and other
  framework-only parts show their accessibility label as the locator.
- Floating menu: the open motion swings items along an arc with a small detent
  overshoot, staggered, interruptible, closing faster; items are bigger (52px) and the
  ring radius is computed (clears the button, 20px between neighbours): a full ring in
  open space, a narrower arc near edges and corners, always fully on screen.
- The shared list rows use flat press feedback (no expanding ripple).
- Known limits: hit testing cannot see overlays that are not hit-testable
  (`IgnorePointer`); the date-picker / time-dial parts have no app source to inject
  into. Network simulation is not part of this change.

- Xray: **pick on the device, generate from the pick.** Select any widget (not only
  `defaultTargets`; `Text` included) with a checkbox in the inventory or a
  "Select for generation" button in the badge sheet; count, clear and a
  "3 selected" chip are visible. New **Show all widgets** toggle
  (`XrayController.showAllWidgets`, `XrayScanner.scan(includeAllWidgets:)`) lists
  `Text` and other non-plumbing widgets; with creation tracking only widgets the
  app itself created are listed. **Export selection** (copy / `onShare` / save
  `xray_selection_<timestamp>.json` next to the log files, listed in Log files):
  `{version, generatedAt, entries[{id, widgetType, label, screen, file, line,
  column, index, matchStrategy}]}`. The source location comes from Flutter's
  widget creation tracking (`XraySourceLocator`); without it entries fall back
  to screen + type + label. CLI: `xray_generate --selection <json>` injects only
  the listed widgets (ignores the widget catalog), matches by location, else by
  screen/type/label when unique, never guesses, and reports injected / already
  had an id / not found / ambiguous / skipped (unsafe); `--dry-run`, idempotent,
  const-safe (parameter defaults are skipped). Type-based generation without the
  flag is unchanged and now documented as the fallback. New API:
  `XrayController.pick/unpick/togglePick/clearPicks/picks/exportSelection`,
  `XrayPick`, `XraySelectionDocument`, `DevtoolsLogger.saveTextFile` /
  `saveXraySelection`. New `DevtoolsStrings` getters (en + id).
- Logs: optional rotating **file persistence** (`LogsConfig.enableFileLog`,
  `logDirectory`, `maxFileSizeBytes`, `maxFiles`, `fileLogLevel`) via the new
  `path_provider` dependency. Batched async writes on one open handle, flushed
  on pause / detach and on error entries; a failing write turns it off with one
  warning. **Crash report**: `Devtools.buildReport()` plus Share / Copy / Save
  report and a Log files page in the Logs screen. **Pretty console**
  (`prettyConsole`, `ansiColors`, pure `LogConsoleFormatter`). Bloc / Riverpod
  helpers (`Devtools.logBloc*`, `Devtools.logRiverpod*`, `DevtoolsEventFormatter`)
  with README observers; no new dependency for them.
- Values: shared `DevtoolsValueFormatter` (toJson / toMap / enum / toString,
  cycle and size guards, opaque-type hint) and italic `// Type` hints
  (`DevtoolsConfig.showValueTypes`, toggle button on the Router / Network / Logs
  pages) for route args / extra / params, JSON bodies, headers and log errors.
  Copies never contain the hints.
- Release / disabled: one resolved `Devtools.enabled` (`Devtools.init`,
  `Devtools.activate`, `DevtoolsConfig.allowInRelease`). When off, the wrapper
  returns the child before doing any work and every API, the Dio interceptor, the
  http client and the navigator observer are cheap pass-throughs. README now has
  Install / Uninstall sections and the honest release-cost note.
- Efficiency: fixed-size circular `RingBuffer` with a no-copy `view`; the
  floating menu listens to `hasFailures` / `hasErrors` booleans instead of whole
  stores; network and route data stored raw and formatted lazily (memoized per
  entry), bodies capped with the real size kept, `NetworkEntry.requestBody` /
  `responseBody` are lazy; `DevtoolsTheme` (and its parts) has value equality;
  the overlay and badge layer sit in `RepaintBoundary`s. Internal behaviour
  change: `NetworkStore.failedCount` and `DevtoolsLogger.errorCount` are
  incremental counters.

- Router inspector (5th tool, `DevtoolsTool.router`): `DevtoolsNavigatorObserver`
  records push / pop / replace / remove into a live stack and a capped history
  (`RouterInspectorConfig.maxHistory`). Page with Stack and History sections
  (filter by event type, search names / param values), route detail with path
  params, query params, arguments / extra as pretty JSON and copy actions.
  go_router / auto_route are optional and duck-typed: built-in heuristics plus
  `RouterInspectorConfig.stateExtractor` and `RouteDetails.fromState`. New
  `DevtoolsConfig.router`, `Devtools.router`, `RouterStore`, `RouteEntry`,
  `RouteFilter`, `RouteParser`, en + id strings.
- Radial menu: 5 items; arcs with many items on a narrow sweep (corners) grow
  their radius so icons never overlap.
- Menu notifications are now a plain red dot (no number) on the Network / Logs
  icons and the main button. `showBadgeCounts` keeps its name and toggles the
  dot. When the Xray green dot shares an icon with the red dot, it moves to the
  bottom-right.

- Theming: new `DevtoolsTheme` design tokens (colors, semantic status / method /
  level colors, type scale, spacing, radius, sizes), `DevtoolsTheme.light()`,
  `DevtoolsTheme.fromMaterialTheme`, `DevtoolsThemeScope` and
  `DevtoolsConfig.theme`. Default is now a dark grey / black debugger palette.
- Consistent UI: shared `DevtoolsAppBar`, `DevtoolsScaffold`, search field,
  filter chip, pill, list row, toolbar, empty state, section header, key/value
  row, switch row and divider (`lib/src/core/ui/`) replace per-tool one-offs.
  Monospace is used only for code-like content, the UI font for everything else.
- DB: requires `db_lens ^1.4.0`. `DbLensBridge` derives a `DbLensThemeData` from the
  active `DevtoolsTheme` and passes it via `DbLensConfig(theme:)`, so the db_lens
  browser page (and its console, dialogs, snackbars) follows the devtools theme.
- Removed the static `UiUtils.statusColor` and color constants and
  `LogsTab.levelColor` (use `DevtoolsTheme`).

## 0.1.0

Initial release, before the package was published (internal use only).

- `FlutterDevtoolsKit` wrapper: freely draggable floating button (clamped
  on-screen, no snapping) that remembers its position for the session and fans
  out a radial menu (Network, Logs, DB, Xray) with a dimmed scrim and staggered
  animation. The arc adapts to any position (full circle in the middle,
  partial arc near edges and corners). Each icon opens that tool's own full
  page; the floating button hides while a page is open. Count badges for failed
  requests and error logs. Works above `MaterialApp` (own Overlay, Navigator,
  Localizations, Theme). Returns the child directly when disabled or in
  release (unless `allowInRelease`).
- Network: Dio interceptor, `package:http` wrapper and global `dart:io`
  `HttpOverrides` capture, with de-duplication (zone flag + marker header that
  is stripped before sending). Ring buffer, search / error filter, detail view
  (overview, request, response, pretty JSON), copy as cURL, header masking.
- Logs: `Devtools.log` / `DevtoolsLogger`, five levels, tags, ring buffer.
  Console capture (`debugPrint`, `print` via zone, Flutter / platform errors)
  is **off by default** and can be toggled at runtime. Filters by source,
  level, tag, text and mute patterns (`/regex/` or substring). Copy / share
  export.
- DB: embeds the `db_lens` panel (`db_lens: ^1.2.0`) plus a launcher for its
  full browser.
- Xray: the menu icon is a toggle (tap = badges on/off with active indicators,
  long-press = Xray page). Runtime identifier inspector (color-coded badges for
  `Semantics(identifier)` and `ValueKey<String>`, missing-ID highlight,
  tap-to-inspect sheet, searchable inventory) and the
  `dart run flutter_devtools_kit:xray_generate` CLI (deterministic snake_case
  ids, idempotent, const-safe).
- English and Indonesian UI strings (`DevtoolsStrings`), resolved from the app
  locale, then the device locale. Overridable with `locale:` or custom
  `strings:`.
