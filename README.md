# flutter_devtools_kit

A private in-app debug toolkit for Flutter. Wrap your app once and get a
draggable floating button that fans out a radial menu with four tools:

| Tool | What it does |
|------|--------------|
| **Network** | Captures Dio, `package:http` and plain `dart:io` requests. Search, filter, detail view, copy as cURL. |
| **Logs** | App log console with levels, tags, search, mute patterns, optional console capture, copy / share. |
| **DB** | Embeds [`db_lens`](https://pub.dev/packages/db_lens) to browse SQLite and SharedPreferences. |
| **Xray** | QA widget identifier inspector (on-screen ID badges) plus a CLI that injects identifiers into your code. |

The UI follows the device language (English and Indonesian built in).

## Install

```yaml
dependencies:
  flutter_devtools_kit:
    path: ../devtools   # or a git dependency
```

Requires Flutter 3.35+ (Dart 3.9+).

## Quickstart

```dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';

void main() {
  Devtools.init(); // optional but recommended: installs capture hooks early
  runApp(
    FlutterDevtoolsKit(
      enabled: !kReleaseMode,
      allowInRelease: false, // true only for QA builds
      child: const MyApp(),
    ),
  );
}
```

Put the wrapper **above** `MaterialApp`. It brings its own `Overlay`,
`Navigator`, `Localizations` and `Theme`, so it never depends on the app's.
When disabled (or in release without `allowInRelease`) it returns `child`
directly: no extra widgets, no hooks, no overhead.

### The floating menu

- The round button is **freely draggable anywhere** (no edge snapping); it is
  only clamped so it stays fully on screen inside the safe area. The position
  is remembered for the session.
- Tap it: a dimmed scrim appears, the button rotates into an X and 4 icons
  (Network, Logs, DB, Xray) fan out. Tap the scrim or the button to close.
- The arc adapts to **any** position: in the middle the icons surround the
  button (full circle); near an edge or corner they fan out away from it. Icons
  never leave the screen. Dragging collapses the menu first.
- Tapping an icon closes the menu and opens that tool's **own full page**
  (AppBar with a back button that returns to the app). There are no tabs; pages
  such as request detail push on top within the tool. The floating button is
  hidden while a tool page is open.
- Logs and Network icons show a red count (error logs, failed requests).
  Disable with `DevtoolsConfig(showBadgeCounts: false)`.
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
  ),
  xray: XrayConfig(autoRescanInterval: Duration(milliseconds: 900)),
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

Tap a badge for the detail sheet (widget, screen, label, suggested ID) with a
one-tap **Copy ID**. The Xray screen lists everything with a filter (All / Has
ID / Missing ID), search, and tap-to-copy. Typed text is never read; labels
come from static widget data only.

### Generate identifiers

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
- limited to `lib/**.dart`, skipping `*.g.dart`, `*.freezed.dart`, `build/`,
  hidden directories and symlinks.

It is token based (no analyzer dependency). Review the diff before committing.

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

## Example

`example/` exercises everything: Dio, `package:http` and raw `dart:io`
requests against jsonplaceholder, log buttons, sqflite and shared preferences
registered with db_lens, and widgets with and without identifiers.

```bash
cd example && flutter run
```

## Development

```bash
flutter pub get
flutter analyze
flutter test
```
