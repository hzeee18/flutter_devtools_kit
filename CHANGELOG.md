# Changelog

## Unreleased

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

First release (private package).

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
