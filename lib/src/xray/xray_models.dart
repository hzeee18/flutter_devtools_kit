import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Element, ScrollableState;

import 'core/xray_selection.dart';
import 'xray_source_locator.dart';

/// How a widget is identified.
enum XrayIdType { semantics, valueKey, both, missing }

/// Which surface of the app a widget lives on. Dialogs, sheets, menus, drawers,
/// snackbars... are built in other overlay entries than the page.
enum XrayLayer { dialog, bottomSheet, menu, drawer, snackbar, banner, tooltip, page }

/// Inventory filter.
enum XrayFilter { all, hasId, missingId }

/// A widget found by a scan.
@immutable
class XrayNode {
  const XrayNode({
    required this.uid,
    required this.widgetType,
    required this.screenName,
    required this.suggestedId,
    required this.bounds,
    required this.depth,
    this.semanticsId,
    this.keyId,
    this.label,
    this.onScreen = true,
    this.visibleBounds,
    this.index = 1,
    this.sourceFile,
    this.sourceLine,
    this.sourceColumn,
    this.layer = XrayLayer.page,
    this.covered = false,
    this.customId,
    this.element,
    this.scrollable,
    this.revealOffset,
    this.anchorType,
    this.a11yLabel,
    this.locateOnly = false,
    this.partlyCovered = false,
    this.frameworkInternal = false,
  });

  final String uid;
  final String widgetType;
  final String screenName;

  /// `Semantics(identifier: ...)` value, if any.
  final String? semanticsId;

  /// `ValueKey<String>` value, if any.
  final String? keyId;

  /// Deterministic id proposed for widgets that have none.
  final String suggestedId;

  /// Human readable label (visible text, hint, tooltip, icon).
  final String? label;

  /// Position in the HUD coordinate space.
  final Rect bounds;
  final int depth;

  /// False for widgets that are built but not visible: scrolled out of view,
  /// clipped away by a scroll viewport, or hidden under a bar / the status bar.
  final bool onScreen;

  /// The part of [bounds] that is really visible (every enclosing clip, the app
  /// bars and the system bars applied). Null when [onScreen] is false.
  final Rect? visibleBounds;

  /// 1-based position among widgets of the same type on the same screen.
  final int index;

  /// Where the widget was created in source (`file:///...`), when the build
  /// tracks widget creation (debug, `--track-widget-creation`); else null.
  final String? sourceFile;
  final int? sourceLine;
  final int? sourceColumn;

  /// Surface the widget is on (page, dialog, bottom sheet, menu, ...).
  final XrayLayer layer;

  /// True when a modal barrier (dialog, sheet, menu, open drawer) covers the
  /// widget: it is still built but cannot be tapped.
  final bool covered;

  /// Id typed by hand on the device. Wins over [suggestedId]; ignored when the
  /// widget already has a real identifier.
  final String? customId;

  /// The live element, weakly held (never keeps a dead page alive). Used to
  /// re-resolve the bounds when locating; null when not tracked.
  final WeakReference<Element>? element;

  /// Nearest scrollable at scan time (weak) and the scroll offset that centres
  /// this widget in it. Lets Xray scroll back to a widget a lazy list has since
  /// destroyed. Null outside scrollables.
  final WeakReference<ScrollableState>? scrollable;
  final double? revealOffset;

  /// When the widget itself is framework-built, the source location above points
  /// at a widget the app wrote that stands for it (the `Icon` inside a
  /// `BottomNavigationBarItem`, the `Tooltip` behind a bubble). This is that
  /// widget's type; the export and the CLI use it instead of [widgetType].
  final String? anchorType;

  /// Accessibility label / value from Flutter's own semantics, an alternative
  /// locator (Appium, Maestro, Patrol) for widgets that cannot take an id.
  final String? a11yLabel;

  /// Listed so it can be found on screen, but nothing in app source maps to it
  /// (an ambiguous tooltip bubble): it cannot be injected.
  final bool locateOnly;

  /// Some of the widget is under another widget (hit-test sampling).
  final bool partlyCovered;

  /// Built entirely by the framework (date-picker cell, time dial): no app
  /// source exists, so no id can be injected.
  final bool frameworkInternal;

  /// True when an id can be injected into app source for this widget.
  bool get injectable => !locateOnly && !frameworkInternal;

  /// Whether `xray_generate --selection` can actually find this widget again.
  ///
  /// Without a creation location the CLI has to match the label as a string
  /// literal, which an app that builds its labels at runtime (i18n) never has.
  /// A widget that already carries an id needs nothing generated.
  ///
  /// When the build records no creation locations at all, matching by label is
  /// the designed path rather than a shortfall, so this stays true: the lack of
  /// a location says nothing about this particular widget.
  bool get canGenerate => injectable && (hasSource || hasId || !XraySourceLocator.isAvailable);

  /// Whether the accessibility label is the way to target this widget.
  bool get usesA11yLocator => !hasId && !injectable && (a11yLabel?.isNotEmpty ?? false);

  /// Whether the user can give this widget a custom id (it has no real one).
  bool get canRename => !hasId;

  /// Whether [primaryId] is a hand-typed id.
  bool get isCustom => !hasId && customId != null;

  /// Same node with [id] as its custom id (null clears it).
  XrayNode withCustomId(String? id) => XrayNode(
    uid: uid,
    widgetType: widgetType,
    screenName: screenName,
    suggestedId: suggestedId,
    bounds: bounds,
    depth: depth,
    semanticsId: semanticsId,
    keyId: keyId,
    label: label,
    onScreen: onScreen,
    visibleBounds: visibleBounds,
    index: index,
    sourceFile: sourceFile,
    sourceLine: sourceLine,
    sourceColumn: sourceColumn,
    layer: layer,
    covered: covered,
    customId: id,
    element: element,
    scrollable: scrollable,
    revealOffset: revealOffset,
    anchorType: anchorType,
    a11yLabel: a11yLabel,
    locateOnly: locateOnly,
    partlyCovered: partlyCovered,
    frameworkInternal: frameworkInternal,
  );

  bool get hasSource => sourceFile != null && sourceLine != null && sourceColumn != null;

  /// Snapshot used by "select for generation" / export.
  XrayPick toPick() => XrayPick(
    id: primaryId,
    widgetType: anchorType ?? widgetType,
    screen: screenName,
    label: label,
    file: sourceFile,
    line: sourceLine,
    column: sourceColumn,
    index: index,
  );

  bool get hasSemantics => semanticsId != null && semanticsId!.trim().isNotEmpty;
  bool get hasKey => keyId != null && keyId!.trim().isNotEmpty;
  bool get hasId => hasSemantics || hasKey;

  XrayIdType get idType {
    if (hasSemantics && hasKey) return XrayIdType.both;
    if (hasSemantics) return XrayIdType.semantics;
    if (hasKey) return XrayIdType.valueKey;
    return XrayIdType.missing;
  }

  /// The id to copy: Semantics first, then key, then the suggestion.
  String get primaryId {
    if (hasSemantics) return semanticsId!.trim();
    if (hasKey) return keyId!.trim();
    return customId ?? suggestedId;
  }

  String get badgePrefix => switch (idType) {
    XrayIdType.both => 'SEM+KEY',
    XrayIdType.semantics => 'SEM',
    XrayIdType.valueKey => 'KEY',
    // No id is possible but Flutter's accessibility label can target it.
    XrayIdType.missing => usesA11yLocator ? 'A11Y' : 'MISSING',
  };
}

/// Immutable result of one scan.
@immutable
class XrayScanResult {
  XrayScanResult({required this.scannedAt, required List<XrayNode> nodes})
    : nodes = List<XrayNode>.unmodifiable(nodes);

  factory XrayScanResult.empty() =>
      XrayScanResult(scannedAt: DateTime.fromMillisecondsSinceEpoch(0), nodes: const <XrayNode>[]);

  final DateTime scannedAt;
  final List<XrayNode> nodes;

  int get total => nodes.length;

  /// Nodes behind an open dialog / sheet / menu: built, not tappable.
  int get coveredCount => nodes.where((n) => n.covered).length;

  /// Nodes inside the viewport: exactly what the badge overlay draws.
  List<XrayNode> get onScreenNodes => nodes.where((n) => n.onScreen && !n.covered).toList();
  int get offScreenCount => nodes.where((n) => !n.onScreen).length;
  int get hasIdCount => nodes.where((n) => n.hasId).length;
  int get missingCount => nodes.where((n) => !n.hasId).length;

  /// Nodes matching [filter] and [query] (id / type / label / screen), top
  /// surface first (dialog, sheet, menu, ... page), covered widgets last.
  List<XrayNode> filtered(XrayFilter filter, String query) {
    final q = query.trim().toLowerCase();
    final out = nodes.where((n) {
      switch (filter) {
        case XrayFilter.all:
          break;
        case XrayFilter.hasId:
          if (!n.hasId) return false;
        case XrayFilter.missingId:
          if (n.hasId) return false;
      }
      if (q.isEmpty) return true;
      return n.primaryId.toLowerCase().contains(q) ||
          n.widgetType.toLowerCase().contains(q) ||
          n.screenName.toLowerCase().contains(q) ||
          (n.label?.toLowerCase().contains(q) ?? false);
    }).toList();
    // Stable: DFS order is kept inside a group.
    int rank(XrayNode n) => n.covered ? XrayLayer.values.length : n.layer.index;
    final indexed = <(int, XrayNode)>[for (var i = 0; i < out.length; i++) (i, out[i])];
    indexed.sort((a, b) {
      final c = rank(a.$2).compareTo(rank(b.$2));
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
    return <XrayNode>[for (final e in indexed) e.$2];
  }
}
