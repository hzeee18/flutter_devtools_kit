# flutter_devtools_kit

An in-app debug toolkit for Flutter. Wrap your app once and get a draggable
floating button that fans out a radial menu with six tools:

| Tool | What it does |
|------|--------------|
| **Network** | Captures Dio, `package:http` and plain `dart:io` requests. Search, filter, detail view, copy as cURL. |
| **Logs** | App log console with levels, tags, search, mute patterns, optional console capture, copy / share. Carries a **Build Information** panel: what the toolkit can detect plus whatever the app passes in `LogsConfig.extraReportInfo`. |
| **DB** | Embeds [`db_lens`](https://pub.dev/packages/db_lens) to browse SQLite and SharedPreferences. |
| **Xray** | QA widget identifier inspector (on-screen ID badges), pick-on-device selection, and a CLI that injects identifiers only for the widgets you picked (or, as a fallback, by widget type). |
| **Router** | Live navigation stack and route history with parsed path / query params and arguments. Plain Navigator out of the box; go_router / auto_route optional. |
| **Simulation** | Network fault injection: delay, forced errors, offline, mock responses. See "Network Simulation". |

The UI follows the device language (English and Indonesian built in).

## What is captured, and what is hidden

The Network inspector stores request and response **bodies**, and offers copy
and cURL export — so a captured body travels further than the screen it was
shown on.

Two defences are on by default:

- **Headers**: values of `authorization`, `cookie`, `set-cookie` and friends are
  replaced with `***` (`NetworkConfig.sensitiveHeaders`).
- **Bodies**: in JSON and form-encoded bodies, values of credential keys —
  `token`, `access_token`, `refresh_token`, `password`, `client_secret`,
  `api_key` and others — are replaced too (`NetworkConfig.sensitiveBodyKeys`).
  Masking happens where the body is stored, so the detail page, copy, cURL and
  the crash report all read the masked value.

**What is not covered.** Bodies that are neither JSON nor form-encoded are kept
as they are: guessing at secrets inside free text would corrupt bodies without
reliably finding anything. A credential in a URL path or query string is not
masked either. For endpoints that must never be recorded at all, drop them
before capture:

```dart
DevtoolsConfig(
  network: NetworkConfig(ignoreUrl: (uri) => uri.host == idpHost),
)
```

`captureDartIo` is `true` by default, which installs a global `HttpOverrides`
and therefore sees traffic from clients you did not wire up yourself. Native
code (a plugin doing its own HTTP) is not captured.

## Screenshots

| Radial menu | Network | Logs + Build Information |
|---|---|---|
| ![Radial menu](doc/screenshots/01-radial-menu.png) | ![Network](doc/screenshots/02-network.png) | ![Logs](doc/screenshots/03-logs.png) |

| Simulation | Endpoint rule | Xray |
|---|---|---|
| ![Simulation](doc/screenshots/04-simulation.png) | ![Endpoint rule](doc/screenshots/05-endpoint-rule.png) | ![Xray](doc/screenshots/06-xray.png) |

> Community package. Not affiliated with, endorsed by, or part of Google or
> the Flutter team. "Flutter" is a trademark of Google LLC.

## Install

Three lines get you everything (Network, Logs, DB, Xray, Router):

```yaml
dev_dependencies:
  flutter_devtools_kit: ^0.4.1
```

```dart
void main() => runApp(const FlutterDevtoolsKit(child: MyApp())); // 1. wrap the app
// 2. optional: Dio -> dio.interceptors.add(DevtoolsDioInterceptor());
// 3. optional: MaterialApp(navigatorObservers: [DevtoolsNavigatorObserver()])
```

Requires Flutter 3.35+ (Dart 3.9+). Everything else is optional and listed
below.

## Quickstart

```dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';

void main() {
  Devtools.init(); // optional but recommended: installs capture hooks early
  runApp(
    const FlutterDevtoolsKit(
      allowInRelease: false, // true only for QA builds
      child: MyApp(),
    ),
  );
}
```

Put the wrapper **above** `MaterialApp`. It brings its own `Overlay`,
`Navigator`, `Localizations` and `Theme`, so it never depends on the app's.

### Release builds: it does nothing

`Devtools.enabled` is resolved once (by `Devtools.init` or the wrapper): off in
release unless `allowInRelease: true` (wrapper or `DevtoolsConfig`), and off
when `enabled: false`. `allowInRelease` is the only release gate — do not also
pass `enabled: !kReleaseMode`, or the kit switches itself off in exactly the
QA build you meant to enable. While off:

- the wrapper returns your `child` itself (no extra widget, no observer, no
  timer, no `HttpOverrides`, no `path_provider` call);
- `Devtools.init`, `Devtools.log`, `Devtools.setConsoleCapture`, the bloc /
  riverpod helpers and `Devtools.buildReport` return immediately and allocate
  nothing (the stores are created lazily and never touched);
- `DevtoolsDioInterceptor`, `DevtoolsHttpClient` and `DevtoolsNavigatorObserver`
  pass straight through without recording, so a forgotten one costs a bool check.

Honest cost: the package is a normal `dependencies` entry (it is imported from
`lib/`), so its code is **compiled into release builds** and it pulls `dio`,
`http`, `db_lens` and `path_provider` with it. At runtime it is a no-op, but
the binary size is not zero. If that matters for a store build, use a git
dependency on a separate entry point or a flavor and remove the wrapper from the
release flavor (see "Uninstall").

### Cost while the panel is closed

Capturing never rebuilds your app: stores are plain `ChangeNotifier`s that only
an open tool page listens to, and the floating menu listens to two booleans
("any failed request?", "any error log?") that flip rarely, so it does not
rebuild per entry. Entries are stored raw and only turned into text (pretty
JSON, cURL, type hints, route arguments) when a detail screen shows them, then
memoized on the entry. Buffers are fixed-size circular arrays (O(1) append, no
growth, no copy when the list is read), bodies are capped
(`NetworkConfig.maxBodyBytes`, default 256 KB, the real size is still kept),
and Xray only scans while its badges are on.

### The floating menu

- The round button is **freely draggable anywhere** (no edge snapping); it is
  only clamped so it stays fully on screen inside the safe area. The position
  is remembered for the session.
- Tap it: a dimmed scrim appears, the button rotates into an X and 6 icons
  (Network, Logs, DB, Xray, Router, Simulation) fan out. Tap the scrim or the button to close.
- The arc adapts to **any** position: in the middle the icons surround the
  button (full circle); near an edge or corner they fan out away from it. Icons
  never leave the screen. Dragging collapses the menu first.
- Tapping an icon closes the menu and opens that tool's **own full page**
  (AppBar with a back button that returns to the app). There are no tabs; pages
  such as request detail push on top within the tool. The floating button is
  hidden while a tool page is open.
- The Network icon shows a small red dot, no number, when a request failed.
  Logs carry no dot: they always have entries, so a badge there would be on
  permanently and mean nothing. Disable the dot with
  `DevtoolsConfig(showBadgeCounts: false)`.
- The main button carries **one dot only**: green, when a tool is active (Xray
  badges on, or Network Simulation on). Alerts stay on the tool's own icon inside the menu.
- **Xray icon is a toggle:** **tap switches the on-screen ID badges on/off**
  and closes the menu so you see them on the app; **long-press opens the Xray
  page** (inventory, search, copy ID). While badges are on, the Xray icon is
  highlighted with a green dot and the main button gets a green ring and dot.

### Configuration

```dart
Devtools.init(const DevtoolsConfig(
  network: NetworkConfig(
    maxEntries: 500,
    maskSensitiveHeaders: true,                 // default
    sensitiveHeaders: {'authorization', 'cookie', 'set-cookie', 'x-api-key'},
    maxBodyBytes: 256 * 1024,
    captureDartIo: true,                        // global HttpOverrides
    ignoreUrl: _isImageHost,                    // bool Function(Uri)
  ),
  logs: LogsConfig(
    maxEntries: 2000,
    captureConsole: false,                      // default: off
    mutePatterns: ['/heartbeat/', 'noisy line'],
    enableFileLog: false,                       // see "Logs": rotating files
    prettyConsole: false,                       // see "Logs": colored console
  ),
  router: RouterInspectorConfig(maxHistory: 200),
  xray: XrayConfig(autoRescanInterval: Duration(milliseconds: 900)),
  showValueTypes: true,                         // `// Type` hints next to values
  allowInRelease: false,                        // true only for QA builds
  locale: Locale('id'),                         // force a language (optional)
  onShare: (text, {subject}) => Share.share(text, subject: subject),
));
```

`FlutterDevtoolsKit(config: ...)` accepts the same object. If you omit it, the
config passed to `Devtools.init` is used.

## Network

Three capture paths, all feeding one ring buffer:

```dart
// (a) Dio. Add as the last interceptor.
final dio = Dio()..interceptors.add(DevtoolsDioInterceptor());

// (b) package:http
final client = DevtoolsHttpClient(); // wraps http.Client(), or pass your own

// (c) Everything else on dart:io is captured automatically by the global
//     HttpOverrides installed by Devtools.init() / FlutterDevtoolsKit.
```

**No duplicates.** Dio and `package:http` use `dart:io` underneath, so (c)
would see their requests again. Requests from (a) and (b) are therefore marked
and the `dart:io` layer skips them:

- `DevtoolsHttpClient` runs `send` inside a zone carrying a private flag. The
  `dart:io` layer reads the flag when the request is opened and skips it.
  Nothing is added to the request.
- `DevtoolsDioInterceptor` adds an internal header (`x-devtools-kit-skip`).
  The `dart:io` layer removes it before the first byte is written and skips the
  request, so the server never sees it. The header is only added while the
  `dart:io` capture is active.

Create your `Dio` / `HttpClient` after `Devtools.init()`; a client created
earlier does not go through the override.

The UI lists method, status color, URL, duration and size; filter by text or
errors only; the detail screen has Overview, Request and Response tabs with
pretty-printed JSON and **Copy as cURL**. `Authorization`, `Cookie` and
friends are masked as `***` by default (also in cURL output).

## Network Simulation

Fault injection so QA can test slow networks, failures and odd responses
**without touching the backend**. Open **Simulation** in the floating menu.
Everything is **off by default**.

A request gets exactly one effect: **let it through**, **fail the connection**
(no connectivity, connection/receive timeout, refused, no route) or **answer
with a response** (any status, your own headers and body). A **delay** can be
added on top of any of them — except an offline request, which never leaves.

**Packet loss** drops a share of requests at random and lets the rest go on as
chosen, which is what a weak signal really does — it finds double-taps, missing
retries and spinners that never end. The page reports what it actually dropped,
since the share asked for and the share that happened are not the same thing.

Delay presets, slowest first: **2G**, **Edge**, **Slow 3G**, **3G**, **4G**,
**Wi-Fi**. Each adds jitter so the latency is not suspiciously uniform; the
Delay and Jitter fields set any other value.

### Per-endpoint rules

Rules can target one endpoint instead of every request. The quickest way to
make one is from a request you have just seen: open it in **Network** and tap
**Simulate this endpoint** — the pattern arrives filled in.

A pattern that starts with `/` is a **path** and matches on any host. Any other
pattern is matched against `host + path`. Either way the scheme, the port and
the query string are left out, so a rule survives a move between environments.
`*` stands for any run of characters, `/` included; everything else is literal.

```
GET  /api/users/*        that path on any host
Any  api.foo.com/*       every method on that host
POST */checkout          any host, that exact path
GET  a.co/api/users/42   one request, one environment
```

The method is picked from chips (Any, GET, POST, PUT, PATCH, DELETE), so
`GET /users` and `POST /users` can be given different rules.

Rules are tried top to bottom and **the first match wins** — later rules are
not consulted. A rule that matches but simulates nothing still wins, which is
how you let one endpoint through while everything else fails. When no rule
matches, the settings under **Everything else** apply, exactly as before.

A simulated response carries the pattern that claimed it in its SIM pill, so
with several rules in play you can see which one fired.

Rules live in memory: they are gone after a restart.

| Rule | What it does |
|------|--------------|
| **Simulation on/off** | Master switch. Off means zero interference. |
| **Offline** | Every request fails at once, as with no connectivity (no delay). |
| **Delay** | Added latency: presets Slow 3G, 2G, 500 ms, 2 s, or a custom value, with optional jitter (the delay varies by up to +/- jitter). |
| **Force error** | Connection timeout, receive timeout, connection refused, no route, or a chosen status code (400, 401, 403, 404, 429, 500, 502, 503) with an optional body. |
| **Mock response** | Answers with your JSON body, status code and headers. Nothing is sent. The editor validates the JSON and shows the parse error; invalid text is never applied. |

Force error and Mock cannot be on together (turning one on turns the other
off). If both ever reached the planner, precedence is Offline, then Force
error, then Mock. Delay is added to Force error / Mock (not to Offline).

A one-line summary on the page says what is active. While simulation is on, the
**Simulation** icon and the main button carry the same green dot as Xray, so
nobody forgets it.

Defaults from code (they only seed the first start; changes made on the page are
never overridden):

```dart
Devtools.init(const DevtoolsConfig(
  networkSim: NetworkSimConfig(
    enabled: true,
    rules: SimRules(delay: SimDelayRule(enabled: true, delay: Duration(seconds: 2))),
  ),
));
// at runtime
Devtools.networkSim.setEnabled(true);
Devtools.networkSim.update(const SimRules(offline: true));
```

### How it hooks in

It reuses the three capture paths, so Dio, `package:http` and raw `dart:io` are
simulated equally, and the dedupe rules above stay untouched: a request is
simulated exactly **once**, by the highest layer that owns it (the `dart:io`
layer skips requests Dio / `DevtoolsHttpClient` already handled).

- **Delay** waits **before the request goes out** (never before the response),
  then the real request proceeds. So the app sees a slow server.
- **Offline / forced error** fail the request without opening a connection, with
  what the real transport would produce:

  | Path | connection timeout | receive timeout | refused / no route / offline | status code |
  |------|--------------------|-----------------|------------------------------|-------------|
  | Dio | `DioException` `connectionTimeout` | `DioException` `receiveTimeout` | `DioException` `connectionError` (cause: `SocketException`) | `DioException` `badResponse` with a `Response` (or a normal `Response` if `validateStatus` accepts it) |
  | `package:http` | `TimeoutException` | `TimeoutException` | `SocketException` that is also a `ClientException` (like `IOClient`'s) | normal `Response` |
  | `dart:io` | `TimeoutException` | `TimeoutException` | `SocketException` | normal `HttpClientResponse` |

  Refused / no route / offline carry an `OSError` with the platform's errno.
  Messages end with `[simulated]` so a log line is never mistaken for a real
  failure. (Real `dart:io` connect timeouts surface as a `SocketException`;
  the simulation throws `TimeoutException`, what an app sees when it applies
  its own `.timeout()`.) Dio failures go through the rest of your interceptors
  like real ones.
- **Mock / forced status** return a real `Response` / `http.Response` /
  `HttpClientResponse` built from your status, headers and body. Dio gets the
  body in the shape of the request's `responseType` (decoded JSON by default).

Requests are only simulated when they are also recorded (an `ignoreUrl` match is
left alone). Wrap anything the kit or your own tooling must keep real in
`NetworkSimStore.runExempt(() => ...)`.

### Recording

A simulated request is always listed in **Network**, with a purple **SIM** pill
on the row and in the detail (`SIM delayed 800 ms`, `SIM forced 500`,
`SIM offline`, `SIM mocked 200`), plus a note that the result is not real. A
simulated failure's error text starts with `[simulated]`, and the crash report
marks the line `[SIMULATED]`. See `NetworkEntry.simulation`.

### Release / disabled

Exactly like the rest of the kit: when `Devtools.enabled` is false there is no
interception, no delay and nothing recorded; the simulation store is created
lazily and never touched. Turning the kit off at runtime switches simulation off.

### Later: per-endpoint rules

The paths only call `NetworkStore.simPlan(uri, method)`, which asks a
`SimRuleSource.rulesFor(uri, method)`. Today the source returns the one global
`SimRules`; per-endpoint rules mean a source that matches on the request, and
nothing else changes.

## Logs

```dart
Devtools.log('Payment started', tag: 'checkout');
Devtools.log('Boom', level: LogLevel.error, tag: 'api', error: e, stackTrace: st);

// or use the logger directly
Devtools.logger.warning('Slow query', tag: 'db');
```

Levels: verbose, debug, info, warning, error. Explicit logs are **always**
recorded.

**Console capture is off by default** (it is noisy). It covers `debugPrint`,
`print` (via the zone spec below), `FlutterError.onError` and
`PlatformDispatcher.onError`. Turn it on with
`LogsConfig(captureConsole: true)`, with `Devtools.setConsoleCapture(true)`, or
with the switch on the Logs screen. When off, the original handlers are
restored and nothing is buffered.

```dart
runZonedGuarded(
  () => runApp(FlutterDevtoolsKit(child: const MyApp())),
  (e, s) => Devtools.log('Uncaught', level: LogLevel.error, error: e, stackTrace: s),
  zoneSpecification: Devtools.zoneSpecification, // records print() while capture is on
);
```

The Logs screen filters by **source** (App logs / Console / Flutter errors),
**level**, **tag** and text, and can **mute** lines matching a substring or a
`/regex/` (set in config or typed in the filter panel). Long press a line to
copy it, or copy / share everything. Sharing needs `onShare` in the config (the
kit has no share dependency).

### Keep your own logger

`Devtools.log` is optional. The recommended pattern is to keep your own logger
(or Talker) and let the kit *capture* it: turn console capture on and anything
you `debugPrint` / `print` shows up here, so removing the kit later touches a
couple of files instead of every log call. Use `Devtools.log` only for things
you want in the kit on purpose.

### Log files that survive a crash

```dart
LogsConfig(
  enableFileLog: true,            // default: false
  // logDirectory: Directory(...) // default: <app support>/devtools_logs
  maxFileSizeBytes: 2 * 1024 * 1024,
  maxFiles: 3,                    // devtools.log, devtools.1.log, devtools.2.log
  fileLogLevel: LogLevel.info,    // minimum level written to files
)
```

Writes are batched (every ~2 s) and asynchronous on one open handle; they never
throw into your app (a failure turns file logging off and leaves one warning in
the console). Files are flushed immediately when an error is logged and when
the app is paused or detached, so the log is there after a crash or a kill.
Rotation: when the active file would pass `maxFileSizeBytes` it becomes
`devtools.1.log`, the previous `.1` becomes `.2`, and the oldest beyond
`maxFiles` is deleted.

### Crash report

`Devtools.buildReport()` (or `Devtools.logger.buildReport()`) returns one
shareable text: device info (platform, OS, Dart, locale, build mode, plus
`LogsConfig.extraReportInfo` such as your app version), the latest 200 log
entries and the latest 20 requests (method, URL, status, duration; no bodies).
The Logs page has a **more** menu: **Share report** (uses `onShare`, otherwise
copies), **Copy report**, **Save report** (writes `report_<time>.txt` next to
the log files) and **Log files** (list, read, copy, share and delete the files
on disk).

### Pretty console output

```dart
LogsConfig(prettyConsole: true) // ansiColors: null (auto) | true | false
```

Every `Devtools.log` entry is also printed as an aligned line (time, padded
level, `[tag]`, indented multi-line message / error / stack) with ANSI colors
per level. `ansiColors: null` detects support and falls back to plain text (a
phone's stdout is rarely a terminal: set `ansiColors: true` when your IDE run
console renders colors). Independent of console capture; captured `print`
output is not re-printed.

### Bloc and Riverpod

The kit has no dependency on either. It gives you formatters that log with the
tags `bloc` / `riverpod` (so the tag filter works) and pretty-print payloads;
paste the observer:

```dart
// bloc 9.x
class DevtoolsBlocObserver extends BlocObserver {
  @override
  void onEvent(Bloc<dynamic, dynamic> bloc, Object? event) {
    super.onEvent(bloc, event);
    Devtools.logBlocEvent(bloc, event);
  }

  @override
  void onTransition(Bloc<dynamic, dynamic> bloc, Transition<dynamic, dynamic> t) {
    super.onTransition(bloc, t);
    Devtools.logBlocTransition(
      bloc,
      event: t.event,
      currentState: t.currentState,
      nextState: t.nextState,
    );
  }

  @override
  void onChange(BlocBase<dynamic> bloc, Change<dynamic> change) {
    super.onChange(bloc, change);
    // Blocs are covered by onTransition; log Cubit changes here.
    if (bloc is! Bloc) {
      Devtools.logBlocChange(bloc, currentState: change.currentState, nextState: change.nextState);
    }
  }

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    Devtools.logBlocError(bloc, error, stackTrace);
  }
}
// main(): Bloc.observer = DevtoolsBlocObserver();

// flutter_riverpod 3.x (ProviderObserver is a `base` class)
base class DevtoolsProviderObserver extends ProviderObserver {
  @override
  void didAddProvider(ProviderObserverContext context, Object? value) =>
      Devtools.logRiverpodAdd(context.provider, value);

  @override
  void didUpdateProvider(ProviderObserverContext context, Object? previous, Object? next) =>
      Devtools.logRiverpodUpdate(context.provider, previous, next);

  @override
  void providerDidFail(ProviderObserverContext context, Object error, StackTrace stack) =>
      Devtools.logRiverpodFail(context.provider, error, stack);
}
// ProviderScope(observers: [DevtoolsProviderObserver()], child: const MyApp())
```

Riverpod 2.x observers have a different signature
(`didUpdateProvider(ProviderBase provider, Object? previous, Object? next,
ProviderContainer container)`); pass `provider` to the same helpers. Payloads go
through `DevtoolsEventFormatter` (pretty JSON via `toJson()` / `toMap()`,
else `toString()`, capped at 2000 chars). The riverpod 3.x signatures were
checked against the package source; the bloc ones are from memory of bloc
8 / 9, so check them against your version.

## Values and `// Type` hints

Route arguments / `extra`, path and query params, JSON bodies, headers and log
error payloads are all rendered by one `DevtoolsValueFormatter`: primitives as
is, maps / lists as pretty JSON, objects through `toJson()` (then `toMap()`),
enums by name, anything else by `toString()` (freezed / Equatable models read
well). A model whose `toString()` is the default `Instance of 'Foo'` gets a hint
saying to add `toJson()` or use freezed / Equatable. Cycles, deep and huge
values are cut with a marker; formatting never throws.

Each value line carries its type as a trailing, italic, muted `// Type`
(`int`, `String`, `List<String>`, `Map<String, dynamic>`, `User`,
`OrderStatus (enum)`, `null`), in the UI font next to the monospace value. Turn
the hints off with `DevtoolsConfig(showValueTypes: false)` or with the `{}`
button in the Router, Network and Logs pages. Copy buttons always copy the real
value with no hints.

## DB (db_lens)

Register your sources as usual; the DB icon lands you directly in the db_lens
full-page browser (its close button returns to the app). With no registered
source, a short hint page is shown instead.

```dart
final db = await openDatabase('app.db');
DbLens.register('Main DB', db);
DbLens.registerSharedPreferences('Prefs', await SharedPreferences.getInstance());
```

`DbLens`, `DbLensConfig` and `DbLensThemeData` are re-exported from this
package.

## Xray (QA identifier inspector)

Toggle the badges by tapping the Xray icon in the menu (or with the switch on
the Xray page, opened with a long-press). Every actionable widget gets an outline and a badge:

| Badge | Meaning |
|-------|---------|
| green `SEM` | has `Semantics(identifier: ...)` |
| blue `KEY` | has `ValueKey<String>` |
| purple `SEM+KEY` | has both |
| red `MISSING` | actionable widget without an identifier |

Badges stay correct while the app moves: they are dropped on every navigation
(`DevtoolsNavigatorObserver` signals it; without the observer a change in the
set of widgets is detected by the periodic scan) and shown again only after the
layout stopped moving, so a page transition never leaves rectangles of the
previous page behind. Pages covered by another route are not scanned, and
scrolling, rotation and resizing re-measure on the next frame.

Tap a badge for the detail sheet (widget, screen, label, suggested ID) with a
one-tap **Copy ID**. The Xray screen lists everything with a filter (All / Has
ID / Missing ID), search, and tap-to-copy. Typed text is never read; labels
come from static widget data only.

By default only actionable widgets (buttons, inputs, tiles, ...) are listed.
Switch on **Show all widgets** on the Xray page to also list `Text` and every
other non-plumbing widget your app creates, so any of them can be selected
(see below).

### Pick on the device, then generate

Which widgets need an ID is a QA decision, not a type decision: a `Text` often
does (asserting a total or an error message) while many buttons do not. So you
can mark the widgets you care about on the device and have the CLI touch only
those.

1. **Select.** Open the Xray page (long-press the Xray icon), switch on
   **Show all widgets** if the widget is not a button/input, and tick the
   checkbox of each row. Or switch the badges on, tap a badge and press
   **Select for generation** in the detail sheet (picked badges get a check
   mark and a thick outline; a "3 selected" chip with a clear button stays on
   screen). The Xray page shows the count and **Clear selection**. Selections
   survive rescans and navigation, so you can walk through several screens.
2. **Export.** In the Xray page, **Export selection** offers: copy the JSON,
   share it (`DevtoolsConfig.onShare`) and **save to a file** next to the log
   files (`xray_selection_<timestamp>.json`, path shown in a snackbar, also
   listed under Logs > Log files).
3. **Generate.**

   ```bash
   dart run flutter_devtools_kit:xray_generate --selection xray_selection_20260101T101500.json --dry-run
   dart run flutter_devtools_kit:xray_generate --selection xray_selection_20260101T101500.json
   ```

   Only the listed widgets get an identifier; `defaultTargets`, `--widgets` and
   `--all-widgets` are ignored in this mode. `--mode`, `--path` and `--dry-run`
   work as usual.

**Getting the file off the device**

- Share / copy: wire `DevtoolsConfig(onShare: ...)` (e.g. `share_plus`) and use
  **Share selection**, or **Copy selection JSON** and paste it into a file.
- Android (debug build): `adb exec-out run-as <your.package> cat files/devtools_logs/xray_selection_<stamp>.json > selection.json`
  (the default directory is `<app support>/devtools_logs`; list it with
  `adb shell run-as <your.package> ls files/devtools_logs`).
  Or set `LogsConfig(logDirectory: ...)` to a folder you can reach and
  `adb pull` it from there.
- iOS simulator / macOS: the path shown after saving is on your Mac; open it.
  On a real iPhone use Share.

**Export format** (`version` 1):

```json
{
  "version": 1,
  "generatedAt": "2026-01-01T10:15:00.000Z",
  "entries": [
    {
      "id": "cart_page_text_order_total_42",
      "widgetType": "Text",
      "label": "Order total: 42",
      "screen": "cart_page",
      "file": "file:///Users/me/app/lib/cart_page.dart",
      "line": 14,
      "column": 17,
      "index": 1,
      "matchStrategy": "location"
    }
  ]
}
```

**How the CLI finds each widget in source**

- *Source location (exact).* Debug builds started with
  `--track-widget-creation` (the default for `flutter run` in debug and
  `flutter test`) record the file, line and column of every widget
  constructor call; Xray reads it through Flutter's widget inspector
  (`InspectorSerializationDelegate`). `matchStrategy` is `"location"` and the
  CLI jumps straight to that call. The path is matched against `--path` by
  absolute path, then by path suffix (so an export made on another checkout
  still resolves). Widgets created inside the Flutter framework or a pub
  package have no usable location. Profile / release builds, or
  `--no-track-widget-creation`, have none at all.
- *Fallback.* Without a location (`matchStrategy` `"screen+type+label"`) the CLI
  matches screen + widget type + label (a `Text('Total: $x')` literal matches
  its runtime text). It only acts when exactly one candidate matches.
- *Never guesses.* Every entry ends as one of: **injected**, **already had an
  id** (a `key:` / identified `Semantics`, or the id is already in source, so
  re-running is a no-op), **not found**, **ambiguous** (several candidates), or
  **skipped (unsafe)**. The summary lists each one with file:line and the
  reason, then the counts:

  ```
  Selection: 5 entries
    Injected: 3
    Already had an id (skipped): 1
    Not found: 1
    Ambiguous (skipped): 0
    Skipped (unsafe): 0
  ```

  The exit code is 0 even when entries were skipped (read the summary); it is
  1 for an unreadable / invalid selection file or bad options.

`Text` is wrapped like any other widget:
`Semantics(identifier: 'cart_page_text_order_total_42', child: Text('Order total: 42'))`.
Same const rules as below; in addition, a call used as a **parameter default**
(`this.title = const Text('x')`) is skipped in `semantics` mode (use
`--mode key` for it). Because the wrapper is a `Semantics`, a place that needs
a `Text` *by type* (a field declared `final Text title`) will not compile after
wrapping: `flutter analyze` after generating, and review the diff.

### Widgets your design system built

A control inside a package component (the `GestureDetector` inside a
`AppButton`) has its creation location in the package, not in your app, so there
is nothing in your source to put an id on. Xray walks up to the nearest widget
**you** wrote and reports that call site instead, so the entry reads
`AppButton` with your file and line, and the CLI injects there —
`Semantics(identifier: ...)` wraps the component from outside, or `--mode key`
puts a `key:` on it. Both are usable by Appium, Maestro and Patrol.

Two things follow from this:

- The id lands on the component's call, not on the inner control you tapped. If
  several controls of one component are picked, they resolve to the same call
  and the export keeps one entry.
- **Register your components** in `XrayConfig.customTargetWidgets` when you
  can. A registered component is listed in its own right, with its own
  location, label and index — a better entry than any anchor. Anchoring is what
  makes the default behaviour right for components nobody registered.

  ```dart
  DevtoolsConfig(
    xray: XrayConfig(customTargetWidgets: {'AppButton', 'AppTextField', 'AppCard'}),
  )
  ```

When no widget of yours is found above the control either, the entry carries no
location. The Xray page says so while you pick — the export bar reports how
many selected entries have no source location — rather than letting the CLI
fail later. Such an entry can only be matched by `screen + type + label`, and
if your app translates its labels, the label is never a string literal in
source, so that cannot match: pick a widget your own project created, or
re-export from a debug build with `--track-widget-creation`.

### Show on screen, rename, naming template

- **Show on screen** (target icon on a row, or in the badge sheet): the app is dimmed
  and the widget outlined with its id. The mode is view-only and stays until you press
  Back to Xray / Close. Off-screen widgets are scrolled into view first; widgets that
  are covered, gone, or scrolled out of a lazy list say so (the latter offers
  "Scroll to it").
- **Rename**: tap the id (or the pencil) to type your own `snake_case` id. It is kept
  across rescans and navigation and exported as is; the CLI injects it verbatim.
- **Naming**: the Naming row edits the template (`{screen} {file} {widget} {label}
  {index}`) with a live preview. Set the default in code with
  `XrayConfig(namingTemplate: ...)`. `xray_generate --template` uses the same
  placeholders (the screen comes from your source classes there, from the route name
  at runtime).
- **Overlays**: dialogs, sheets, menus, drawers, snackbars and banners are listed under
  their own heading; what they cover is marked and not badged.
- **No id possible**: parts built entirely by Flutter (date-picker cells) show their
  accessibility label (tap to copy) for Appium / Maestro / Patrol. Hit testing
  cannot see overlays that are not hit-testable (`IgnorePointer`).

### Generate identifiers by widget type (fallback)

Without `--selection` the generator decides by widget type: every widget in
`XrayCatalog.defaultTargets` (buttons, inputs, tiles, gestures), plus
`--widgets`, or everything non-layout with `--all-widgets`. Use it for a quick
first pass over a whole app; use the pick-on-device flow above when you know
which widgets matter.

```bash
dart run flutter_devtools_kit:xray_generate --dry-run       # preview
dart run flutter_devtools_kit:xray_generate                 # wrap with Semantics(identifier: ...)
dart run flutter_devtools_kit:xray_generate --mode key      # add key: const ValueKey('...')
dart run flutter_devtools_kit:xray_generate --path lib/screens/login_page.dart
dart run flutter_devtools_kit:xray_generate --widgets MyButton,MyField --template '{screen}_{label}'
```

IDs look like `login_page_elevated_button_sign_in`
(`<screen>_<widget>_<label|index>`). The generator is:

- **deterministic**: same input, same output; duplicates get `_1`, `_2`;
- **idempotent**: widgets with a `key:` or already inside an identified
  `Semantics` are skipped, so a second run changes nothing;
- **const-safe**: in semantics mode the `const` keywords that would break are
  removed (the widget's own and enclosing ones); calls inside `static const`
  style declarations are left alone;
- limited to `lib/**.dart` (or `--path`), skipping `*.g.dart`, `*.freezed.dart`, `build/`,
  hidden directories and symlinks.

It is token based (no analyzer dependency). Review the diff before committing.

## Router

See the live navigation stack and, for every route, the values it was opened
with.

```dart
MaterialApp(
  navigatorObservers: [DevtoolsNavigatorObserver()],
  // ...
);
// go_router: GoRouter(observers: [DevtoolsNavigatorObserver()], ...)
```

That is all a plain Navigator app needs. One observer per Navigator; give nested
Navigators (shell routes, tabs) their own with
`DevtoolsNavigatorObserver(navigatorName: 'shell')`.

**What you see** (Router icon in the floating menu):

- **Stack**: the live stack, top first, each row with its depth (`#0` is the
  bottom); the current route is highlighted.
- **History**: push / pop / replace / remove events, newest first, capped
  (`RouterInspectorConfig.maxHistory`, default 200). Filter by event type and
  search by route name, param value or argument value.
- **Detail** (tap any row): full path / URI, path params, query params,
  arguments and `extra` as collapsible pretty JSON, timestamp, depth, previous
  route, and buttons to copy the route name or the whole entry as text.
- When no observer was created yet, the page says how to add it.

```dart
Devtools.init(DevtoolsConfig(
  router: RouterInspectorConfig(
    maxHistory: 300,
    stateExtractor: ..., // optional, see below
  ),
));
```

(`RouterInspectorConfig`, not `RouterConfig`, to avoid Flutter's own
`RouterConfig`.)

### go_router and auto_route (optional)

The kit has **no dependency** on either package. It always records the route
name and `settings.arguments`, and adds what it can recognise by duck typing:

- A route whose name looks like a go_router template (`/users/:id`) with a
  `Map<String, String>` `arguments` (what go_router puts there) is split into
  path params and query params, and a concrete location is rebuilt
  (`/users/42?tab=posts`).
- An auto_route page (`settings.routeData`) is read for name, matched path,
  path / query params and `args`.
- A path-like route name (`/search?q=dart`) gets its query string parsed.

For the full picture (real URI, `extra`) pass a `stateExtractor`. It is called
when a route is pushed or replaced with the new `Route`; return
`RouteDetails.fromState(...)` of whatever state object your router exposes:

```dart
// go_router: `router` is your GoRouter instance.
RouterInspectorConfig(
  stateExtractor: (route) =>
      RouteDetails.fromState(router.routerDelegate.currentConfiguration),
);

// auto_route: `appRouter` is your RootStackRouter.
RouterInspectorConfig(
  stateExtractor: (route) => RouteDetails.fromState(appRouter.current),
);
```

`fromState` reads `uri`, `pathParameters`, `queryParameters`, `extra`, `name`
(go_router) and `name`, `match`, `pathParams`, `queryParams`, `args`
(auto_route) dynamically and ignores whatever is missing. You can also build a
`RouteDetails(...)` by hand. Fields the hook leaves `null` fall back to the
built-in parsing, and a throwing hook never breaks navigation.

Limits: values are captured when the route is pushed / replaced, so later
changes (e.g. `go_router` query updates on the same page) are not reflected.
`currentConfiguration` is the *current* location, which is the pushed route for
the usual `push` / `go`, but not necessarily for programmatic stack rebuilds.
Duck typing relies on member names of those packages; if a future version
renames them, use a hand-written `RouteDetails`.

## Theming

All tool screens (Network, Logs, DB page chrome, Xray, the radial menu) read
one set of design tokens, `DevtoolsTheme`. The default is a dark "debugger"
palette: near-black background, dark grey surfaces, subtle grey borders, light
grey text and a single cyan accent. Text colors keep WCAG AA contrast.

```dart
// Default: nothing to do. Custom:
Devtools.init(DevtoolsConfig(
  theme: const DevtoolsTheme(accent: Color(0xFFFF8800)),   // tweak tokens
  // theme: DevtoolsTheme.light(),                          // light variant
  // theme: DevtoolsTheme.fromMaterialTheme(myThemeData),   // follow the app
));
```

`DevtoolsTheme.of(context)` resolves: nearest `DevtoolsThemeScope` (provided by
the overlay, so detail pages, sheets and dialogs inside a tool get it), then
`DevtoolsConfig.theme`, then the dark default.

**Fonts.** Monospace (`fontFamily`, default Flutter's built-in `'monospace'`, no
asset needed) is used only for code-like content: URLs, headers, bodies, JSON,
log messages, stack traces and widget IDs. Everything else (titles, labels,
chips, search, timestamps, counts, tooltips) uses `uiFontFamily` (default: the
platform font).

| Token group | Tokens |
|-------------|--------|
| Colors | `background`, `surface`, `surfaceVariant`, `border`, `textPrimary`, `textSecondary`, `textMuted`, `accent`, `onAccent`, `onSolid`, `success`, `warning`, `error`, `info`, `special`, `scrim` |
| Derived colors | `statusColor(code)` (2xx success, 3xx info, 4xx warning, 5xx error), `methodColor(method)`, `levelColor(level)` (verbose to error) |
| Typography | `fontFamily`, `uiFontFamily`, `typeScale` (`title`, `body`, `label`, `code`: size, weight, height) and the styles `title`, `body`, `label`, `code` |
| Metrics | `spacing` (`xs` 4, `sm` 8, `md` 12, `lg` 16, `xl` 24), `radius` (`sm`, `md`, `lg`, `pill`), `sizes` (icons, row / field height, badge) |

The DB tool is themed too: the kit derives a `DbLensThemeData` from your
`DevtoolsTheme` (`lib/src/db/db_lens_bridge.dart`) and passes it through
`DbLensConfig(theme:)` (needs db_lens 1.4+), so the db_lens browser, SQL console,
dialogs and snackbars follow `DevtoolsConfig.theme`, dark or light. db_lens'
language still follows the app / device locale.

## Localization

All text lives in `DevtoolsStrings` (`DevtoolsStringsEn`, `DevtoolsStringsId`).
Resolution order: `config.strings` > `config.locale` > the app locale
(`Localizations.maybeLocaleOf`) > the device locale > English. No
`flutter_localizations` or `intl` needed.

```dart
class MyStrings extends DevtoolsStringsEn {
  const MyStrings();
  @override
  String get tabLogs => 'Console';
}
DevtoolsConfig(strings: MyStrings());
```

## Uninstall / remove

Everything is opt-in, so removal is a short, ordered list. After each step
`flutter analyze` tells you what is left:

1. **Wrapper:** replace `FlutterDevtoolsKit(child: X)` with `X`.
2. **`Devtools.init(...)`:** delete it (and the `DevtoolsConfig` it used).
3. **Dio:** remove `DevtoolsDioInterceptor()` from `dio.interceptors`.
4. **package:http:** replace `DevtoolsHttpClient()` with `http.Client()`.
5. **Router:** remove `DevtoolsNavigatorObserver()` from `navigatorObservers` /
   `GoRouter(observers: ...)`, and any `stateExtractor`.
6. **Logs:** replace `Devtools.log(...)` calls with your own logger (or
   delete them). Remove the `DevtoolsBlocObserver` / `DevtoolsProviderObserver`
   snippets and `zoneSpecification: Devtools.zoneSpecification`.
7. **DB:** `DbLens.register(...)` calls come from `db_lens`; keep or remove them
   with that package.
8. **pubspec:** delete the `flutter_devtools_kit` dependency.

Xray: the identifiers the generator wrote (`Semantics(identifier: ...)`,
`key: const ValueKey(...)`) are plain Flutter built-ins; they stay in your
source and are harmless. The generator has no `--revert` option, so remove them
by hand or with your VCS (`git checkout`, or revert the generator's commit;
running it with `--dry-run` first and committing the result separately makes
that a one-step revert).

## Example

`example/` exercises everything: Dio, `package:http` and raw `dart:io`
requests against jsonplaceholder, log buttons, sqflite and shared preferences
registered with db_lens, widgets with and without identifiers, and Router
buttons (`Navigator.push` with arguments, a named route with typed args, a deep
`/shop/...?color=red` route and "Push 3 levels") that fill the stack.

```bash
cd example && flutter run
```

## Development

```bash
flutter pub get
flutter analyze
flutter test
```
