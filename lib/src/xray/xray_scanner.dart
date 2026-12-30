import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/devtools_config.dart';
import 'core/xray_catalog.dart';
import 'core/xray_naming.dart';
import 'xray_models.dart';
import 'xray_source_locator.dart';

/// Walks the live element tree and reports identified / actionable widgets.
class XrayScanner {
  const XrayScanner({this.config = const XrayConfig()});

  final XrayConfig config;

  /// Framework widgets that must not become the "screen" name.
  static const Set<String> _notScreens = <String>{
    ...XrayCatalog.defaultTargets,
    ...XrayCatalog.plumbing,
    'AppBar',
    'SliverAppBar',
    'BottomNavigationBar',
    'NavigationBar',
    'NavigationRail',
    'Drawer',
    'Card',
    'Container',
    'Text',
    'RichText',
    'Icon',
    'Image',
    'CircleAvatar',
    'Divider',
    'ListView',
    'GridView',
    'CustomScrollView',
    'SingleChildScrollView',
    'PageView',
    'TabBar',
    'TabBarView',
    'Form',
    'FormField',
    'InputDecorator',
    'Tooltip',
    'Badge',
    'Banner',
    'CheckedModeBanner',
    'SnackBar',
    'AlertDialog',
    'SimpleDialog',
    'Dialog',
    'BottomSheet',
    'Scrollable',
    'EditableText',
    'MaterialButton',
    'RawMaterialButton',
    'TapRegion',
    'Localizations',
    'Title',
    'PageStorage',
    'Scrollbar',
    'SelectionArea',
    'SharedAppData',
    'UndoHistory',
    'TextFieldTapRegion',
    'ToggleButtons',
    'DataTable',
    'Stepper',
    // Overscroll / scroll plumbing that wraps every scrollable page.
    'StretchEffect',
    'StretchingOverscrollIndicator',
    'GlowingOverscrollIndicator',
    'ScrollView',
    'NestedScrollView',
    'ReorderableListView',
    'InteractiveViewer',
    'ErrorWidget',
    'DisplayFeatureSubScreen',
    '_ModalBottomSheet',
    '_MenuPanel',
    '_DropdownRoutePage',
    '_Submenu',
    '_StandardBottomSheet',
  };

  /// Leaf widgets listed in "all widgets" mode. Their internals (a `Text`
  /// builds a `RichText`, an `Icon` a `Semantics` + `RichText`) are not listed.
  static const Set<String> _leaves = <String>{
    'Text',
    'SelectableText',
    'RichText',
    'Icon',
    'Image',
  };

  static const List<String> _frameworkPrefixes = <String>[
    'Animated',
    'Cupertino',
    'Sliver',
    'Raw',
    'Stretch',
    'Glow',
    'Overscroll',
  ];
  static const List<String> _frameworkSuffixes = <String>[
    'Theme',
    'Scope',
    'Observer',
    'Region',
    'Indicator',
    'Builder',
    'Transition',
    'Effect',
    'Configuration',
  ];
  static const List<String> _privateScreenSuffixes = <String>[
    'Screen',
    'Page',
    'View',
    'Tab',
    'Host',
    'Dialog',
    'Sheet',
    'Modal',
    'Drawer',
    'Panel',
    'Form',
  ];

  /// Scans [root]. Bounds are relative to [coordinateSpace] (usually the HUD
  /// stack's render object) or global when null.
  ///
  /// Screen segment, best source first: [routeName] (the current route, from
  /// `DevtoolsNavigatorObserver`), else the nearest ancestor widget that reads
  /// like a screen (`*Page`, `*Screen`, `*View`, `*Route`, or the widget that
  /// directly builds a `Scaffold`), else `screen`.
  ///
  /// With [includeOffscreen] widgets that are built but outside [viewport]
  /// (below the fold of a scroll view) are kept and flagged
  /// `XrayNode.onScreen == false`; otherwise they are dropped.
  ///
  /// With [includeAllWidgets] (or `XrayConfig.includeAllWidgets`) every
  /// non-plumbing widget is listed, `Text` included, so any of them can be
  /// picked for generation. The default view stays actionable widgets only.
  XrayScanResult scan(
    BuildContext? root, {
    Size? viewport,
    EdgeInsets safeInsets = EdgeInsets.zero,
    RenderObject? coordinateSpace,
    String? routeName,
    bool includeOffscreen = false,
    bool includeAllWidgets = false,
  }) {
    if (root is! Element || !root.mounted) return XrayScanResult.empty();
    final routeScreen = XrayNaming.screenFromRoute(routeName);
    final includeAll = includeAllWidgets || config.includeAllWidgets;

    final raw = <_Raw>[];
    final counters = <String, int>{};

    // Surfaces. Dialogs, sheets and menus live in other overlay entries than the
    // page, but inside the same element tree, so the walk reaches them. What is
    // painted below an active modal barrier (same Overlay) is flagged covered.
    var layer = XrayLayer.page;
    var overlayStart = -1; // raw.length when the innermost Overlay was entered
    var ignoring = 0; // inside IgnorePointer(ignoring: true)
    var scaffoldStart = 0; // raw.length when the innermost Scaffold was entered
    final tooltips = <(Element, String)>[]; // the app's Tooltip widgets and their messages

    void coverFrom(int start) {
      for (var i = start < 0 ? 0 : start; i < raw.length; i++) {
        raw[i].covered = true;
      }
    }

    void emit(
      Element el,
      String type,
      String screen,
      String? sem,
      String? key,
      int depth, [
      XraySourceLocation? known,
    ]) {
      final bounds = _bounds(el, coordinateSpace);
      if (bounds == null) return;
      final visible = _visibleRect(el, bounds, coordinateSpace, viewport, safeInsets);
      if (visible == null && !includeOffscreen) return;
      final counterKey = '${screen}_$type';
      final idx = (counters[counterKey] ?? 0) + 1;
      counters[counterKey] = idx;
      var source = known ?? XraySourceLocator.of(el);
      String? anchorType;
      // Framework gesture plumbing around a control whose arguments the app wrote
      // (BottomNavigationBarItem.icon): anchor on the app's widget inside it.
      if (source == null && XraySourceLocator.isAvailable && _plumbingTypes.contains(type)) {
        final a = _childAnchor(el);
        if (a != null) {
          source = a.$1;
          anchorType = a.$2;
        }
      }
      // A control a package built around app code (the GestureDetector inside a
      // design-system button): nothing below it belongs to the app, so anchor on
      // the nearest widget above that the app itself wrote. That call site is the
      // only thing in app source an id can be injected into. Tooltip bubbles are
      // anchored by _anchorBubbles instead, by message.
      if (source == null && XraySourceLocator.isAvailable && type != 'TooltipBubble') {
        final a = _ancestorAnchor(el);
        if (a != null) {
          source = a.$1;
          anchorType = a.$2;
        }
      }
      raw.add(
        _Raw(
          el.hashCode,
          type,
          screen,
          sem,
          key,
          _label(el, type),
          idx,
          bounds,
          depth,
          visible,
          source,
          layer,
          WeakReference<Element>(el),
          _scrollAnchor(el),
        )..anchorType = anchorType,
      );
    }

    late final void Function(
      Element el,
      int depth,
      String screen,
      String? pendingSem,
      bool inAtomic,
      bool inTile,
      _Tracker? tracker,
      bool explicitScreen,
      String? hostType,
    )
    visit;

    void inner(
      Element el,
      int depth,
      String screen,
      String? pendingSem,
      bool inAtomic,
      bool inTile,
      _Tracker? tracker,
      bool explicitScreen,
      String? hostType,
    ) {
      final w = el.widget;
      if (w is Offstage && w.offstage) return;
      if (w is Visibility && !w.visible) return;
      // Routes covered by an opaque one stay mounted with their last layout;
      // the Overlay switches their tickers off. Their rectangles are stale.
      if (w is TickerMode && !w.enabled) return;

      // A closed drawer builds only its edge-swipe detector: not a widget to pick.
      if (w is DrawerController && !_drawerOpen(el, w)) return;

      final type = XrayCatalog.normalize(w.runtimeType.toString());
      var nextScreen = screen;
      var nextExplicit = explicitScreen;
      if (routeScreen == null) {
        if (_isScreen(w, type)) {
          nextScreen = XrayNaming.screenName(type);
          nextExplicit = true;
        } else if (!explicitScreen && hostType != null && w is Scaffold) {
          // The widget that directly builds the Scaffold is the screen.
          nextScreen = XrayNaming.screenName(hostType);
          nextExplicit = true;
        }
      }
      // Dialogs, sheets and menus are not built by the page: unless a screen-like
      // widget names them, the surface is their screen (`home_dialog`).
      if (layer != XrayLayer.page && layer != XrayLayer.drawer && !nextExplicit) {
        final seg = XrayNaming.toSnakeCase(layer.name);
        nextScreen = routeScreen != null ? '${routeScreen}_$seg' : seg;
        nextExplicit = true;
      }
      final nextHost = routeScreen == null && _isHostCandidate(w, type) ? type : null;

      if (w is Semantics) {
        final id = w.properties.identifier?.trim();
        if (id != null && id.isNotEmpty) {
          final t = _Tracker();
          el.visitChildren(
            (c) => visit(c, depth + 1, nextScreen, id, inAtomic, inTile, t, nextExplicit, nextHost),
          );
          if (!t.consumed) {
            emit(el, _wrappedType(el), nextScreen, id, _keyString(w.key), depth);
          }
          return;
        }
      }

      var pSem = pendingSem;
      var tr = tracker;
      if (tr != null && tr.consumed) {
        pSem = null;
        tr = null;
      }

      // The tooltip bubble is built by the framework in the overlay: list it so it
      // can be seen and located (mapped to the app's Tooltip further down).
      if (w.runtimeType.toString() == '_TooltipBox') {
        emit(el, 'TooltipBubble', nextScreen, null, null, depth);
        return;
      }
      if (w is Tooltip) {
        final m = w.message;
        if (m != null && m.isNotEmpty) tooltips.add((el, m));
      }

      final keyId = _userKey(w);
      // Actionable widgets always; in "all widgets" mode also every other
      // non-plumbing widget. When the build records creation locations only the
      // ones the app itself created are listed (hides framework internals).
      var isTarget = XrayCatalog.isTarget(type, custom: config.customTargetWidgets);
      XraySourceLocation? known;
      if (!isTarget && includeAll && XrayCatalog.isTarget(type, includeAll: true)) {
        if (XraySourceLocator.isAvailable) {
          known = XraySourceLocator.of(el);
          isTarget = known != null;
        } else {
          isTarget = true;
        }
      }
      final suppressed =
          (inAtomic || (inTile && XrayCatalog.tileInternals.contains(type))) &&
          keyId == null &&
          pSem == null;

      if (!suppressed && (isTarget || keyId != null)) {
        String? consumed;
        if (tr != null && !tr.consumed && pSem != null) {
          consumed = pSem;
          tr.consumed = true;
          pSem = null;
          tr = null;
        }
        emit(el, type, nextScreen, consumed, keyId, depth, known);
      }

      final nextAtomic =
          inAtomic ||
          (isTarget && (XrayCatalog.atomicComposites.contains(type) || _leaves.contains(type)));
      final nextTile = inTile || (isTarget && XrayCatalog.tileComposites.contains(type));
      el.visitChildren(
        (c) =>
            visit(c, depth + 1, nextScreen, pSem, nextAtomic, nextTile, tr, nextExplicit, nextHost),
      );
    }

    visit =
        (
          Element el,
          int depth,
          String screen,
          String? pendingSem,
          bool inAtomic,
          bool inTile,
          _Tracker? tracker,
          bool explicitScreen,
          String? hostType,
        ) {
          if (!el.mounted) return;
          final w = el.widget;
          final prevLayer = layer;
          final prevOverlay = overlayStart;
          final prevIgnoring = ignoring;
          if (w is Overlay) overlayStart = raw.length;
          if (w is IgnorePointer && w.ignoring) ignoring++;
          if (w is ModalBarrier && ignoring == 0) coverFrom(overlayStart);
          final prevScaffold = scaffoldStart;
          if (w is Scaffold) scaffoldStart = raw.length;
          // An open drawer covers its Scaffold's page (its scrim is no ModalBarrier).
          if (w is DrawerController && _drawerOpen(el, w)) coverFrom(scaffoldStart);
          layer = _layerOf(w) ?? layer;
          final startIdx = raw.length;
          try {
            inner(
              el,
              depth,
              screen,
              pendingSem,
              inAtomic,
              inTile,
              tracker,
              explicitScreen,
              hostType,
            );
          } finally {
            layer = prevLayer;
            overlayStart = prevOverlay;
            ignoring = prevIgnoring;
            scaffoldStart = prevScaffold;
          }
          // A bar paints over what was emitted before it in its Scaffold.
          if (_barTypes.contains(w.runtimeType.toString()) && startIdx > scaffoldStart) {
            final bar = _bounds(el, coordinateSpace);
            if (bar != null) {
              for (var i = scaffoldStart; i < startIdx; i++) {
                final v = raw[i].visible;
                if (v != null) raw[i].visible = _subtract(v, bar);
              }
            }
          }
        };

    visit(root, 0, routeScreen ?? 'screen', null, false, false, null, false, null);

    _dropGestureTwins(raw);
    _anchorBubbles(raw, tooltips);
    _hitTestOcclusion(raw, root, coordinateSpace);
    _readSemantics(raw);

    final base = raw
        .map(
          (r) => XrayNaming.buildId(
            screen: r.screen,
            // The anchor, when there is one: the id is injected into that call,
            // so naming the tapped widget would promise the wrong thing to
            // whoever reads the id later. Same rule as XrayNode.toPick().
            widgetType: r.anchorType ?? r.type,
            label: r.label,
            index: r.index,
            template: config.namingTemplate,
          ),
        )
        .toList();
    final unique = XrayNaming.resolveCollisions(base);

    return XrayScanResult(
      scannedAt: DateTime.now(),
      nodes: <XrayNode>[
        for (var i = 0; i < raw.length; i++)
          XrayNode(
            uid: '${i}_${raw[i].type}_${raw[i].hash}',
            widgetType: raw[i].type,
            screenName: raw[i].screen,
            semanticsId: raw[i].sem,
            keyId: raw[i].key,
            suggestedId: unique[i],
            label: raw[i].label,
            bounds: raw[i].bounds,
            depth: raw[i].depth,
            onScreen: raw[i].visible != null,
            visibleBounds: raw[i].visible,
            index: raw[i].index,
            sourceFile: raw[i].source?.file,
            sourceLine: raw[i].source?.line,
            sourceColumn: raw[i].source?.column,
            layer: raw[i].layer,
            scrollable: raw[i].scroll?.$1,
            revealOffset: raw[i].scroll?.$2,
            covered: raw[i].covered,
            element: raw[i].element,
            anchorType: raw[i].anchorType,
            a11yLabel: raw[i].a11y,
            locateOnly: raw[i].locateOnly,
            partlyCovered: raw[i].partlyCovered,
            frameworkInternal: raw[i].internal,
          ),
      ],
    );
  }

  /// Gesture plumbing the framework puts around real controls (a `Tab` sits in
  /// an `InkWell` that builds a `GestureDetector`, all with the same rectangle)
  /// is one row, not three: drops the plumbing and renumbers the survivors.
  static void _dropGestureTwins(List<_Raw> raw) {
    bool plumbing(_Raw r) =>
        (r.type == 'InkWell' || r.type == 'GestureDetector') && r.sem == null && r.key == null;
    bool same(Rect a, Rect b) =>
        (a.left - b.left).abs() < 0.5 &&
        (a.top - b.top).abs() < 0.5 &&
        (a.width - b.width).abs() < 0.5 &&
        (a.height - b.height).abs() < 0.5;
    final drop = <_Raw>{};
    for (var i = 0; i < raw.length; i++) {
      final r = raw[i];
      if (!plumbing(r)) continue;
      for (var j = i + 1; j < raw.length; j++) {
        final q = raw[j];
        if (q.depth <= r.depth) break; // left r's subtree
        // Framework plumbing (no creation location) may be bigger than the
        // control it wraps (a Tab's InkWell includes its padding).
        final framework =
            XraySourceLocator.isAvailable && (r.source == null || r.anchorType != null);
        if (!same(q.bounds, r.bounds) &&
            !(framework &&
                !plumbing(q) &&
                r.bounds.inflate(0.5).overlaps(q.bounds) &&
                r.bounds.inflate(0.5).contains(q.bounds.topLeft) &&
                r.bounds.inflate(0.5).contains(q.bounds.bottomRight))) {
          continue;
        }
        // A real control inside, or (InkWell > GestureDetector) a twin.
        if (!plumbing(q) || (r.type == 'InkWell' && q.type == 'GestureDetector')) {
          drop.add(r.type == 'InkWell' || !plumbing(q) ? r : q);
          break;
        }
      }
    }
    if (drop.isEmpty) return;
    raw.removeWhere(drop.contains);
    final counters = <String, int>{};
    for (final r in raw) {
      final k = '${r.screen}_${r.type}';
      r.index = (counters[k] ?? 0) + 1;
      counters[k] = r.index;
    }
  }

  /// The nearest scrollable of [el] and the scroll offset that centres the widget
  /// in it. Remembered because a lazy list destroys the element once it scrolls
  /// away: this is what lets Xray scroll back to it later.
  static (WeakReference<ScrollableState>, double)? _scrollAnchor(Element el) {
    try {
      final scrollable = Scrollable.maybeOf(el);
      final ro = el.renderObject;
      if (scrollable == null || ro == null) return null;
      final viewport = RenderAbstractViewport.maybeOf(ro);
      if (viewport == null) return null;
      return (
        WeakReference<ScrollableState>(scrollable),
        viewport.getOffsetToReveal(ro, 0.5).offset,
      );
    } catch (_) {
      return null;
    }
  }

  /// Framework gesture plumbing that may wrap controls whose arguments the app wrote.
  static const Set<String> _plumbingTypes = <String>{'GestureDetector', 'InkWell'};

  /// First widget the app itself created inside [el] (a few levels down), with its
  /// location and type: the app's `Icon` inside a framework tile.
  static (XraySourceLocation, String)? _childAnchor(Element el) {
    (XraySourceLocation, String)? found;
    void walk(Element e, int d) {
      if (found != null || d > 8) return;
      final loc = XraySourceLocator.of(e);
      if (loc != null) {
        final t = XrayCatalog.normalize(e.widget.runtimeType.toString());
        if (t.isNotEmpty && !t.startsWith('_')) found = (loc, t);
        return;
      }
      e.visitChildren((c) => walk(c, d + 1));
    }

    el.visitChildren((c) => walk(c, 0));
    return found;
  }

  /// Loop bound for [_ancestorAnchor], not a correctness rule - size is (see
  /// [_ancestorAnchorMaxAreaRatio]). It has to be generous: Flutter's own
  /// Material / Ink plumbing already costs about 20 ancestors, so a measured
  /// design-system button sat 24 above the control it exposes.
  @visibleForTesting
  static int debugAncestorAnchorHops = 64;

  /// How much bigger than the control an ancestor may be and still count as the
  /// component that owns it.
  ///
  /// Distance cannot answer this. Measured: a design-system button is 1.0x to
  /// 1.26x the area of the control inside it, at 12 to 24 ancestors; a control
  /// that is merely one part of a bigger widget sits at 19.6x (a `Stepper`'s
  /// own button) or 187x (a date-picker cell against the whole app) - and 24
  /// hops is in between the two, so no hop threshold separates them.
  static const double _ancestorAnchorMaxAreaRatio = 6;

  /// Nearest widget above [el] that the app itself wrote, with its location and
  /// type: the `AppButton(...)` call around a package-built `GestureDetector`.
  /// Private types are skipped - the CLI needs a constructor call it can find.
  static (XraySourceLocation, String)? _ancestorAnchor(Element el) {
    final box = el.renderObject;
    if (box is! RenderBox || !box.hasSize) return null;
    final area = box.size.width * box.size.height;
    if (area <= 0) return null;
    final limit = area * _ancestorAnchorMaxAreaRatio;

    (XraySourceLocation, String)? found;
    var hops = 0;
    el.visitAncestorElements((a) {
      // Area only grows on the way up, so this is the test and the early stop
      // at once: once an ancestor is clearly bigger than the control, so is
      // everything above it, and the walk ends instead of running to the bound.
      final ro = a.renderObject;
      if (ro is RenderBox && ro.hasSize && ro.size.width * ro.size.height > limit) return false;
      final loc = XraySourceLocator.of(a);
      if (loc != null) {
        final t = XrayCatalog.normalize(a.widget.runtimeType.toString());
        if (t.isNotEmpty && !t.startsWith('_')) {
          found = (loc, t);
          return false;
        }
      }
      return ++hops < debugAncestorAnchorHops;
    });
    return found;
  }

  /// Maps each tooltip bubble back to the app's `Tooltip(...)` (or the control that
  /// builds one, such as `IconButton(tooltip:)`) by message. Not exactly one
  /// match: the bubble stays locate-only.
  static void _anchorBubbles(List<_Raw> raw, List<(Element, String)> tooltips) {
    for (final r in raw) {
      if (r.type != 'TooltipBubble') continue;
      final matches = tooltips.where((t) => t.$2 == r.label).toList();
      if (matches.length == 1 && XraySourceLocator.isAvailable) {
        final el = matches.single.$1;
        var loc = XraySourceLocator.of(el);
        var type = 'Tooltip';
        if (loc == null) {
          var hops = 0;
          el.visitAncestorElements((a) {
            loc = XraySourceLocator.of(a);
            if (loc != null) {
              type = XrayCatalog.normalize(a.widget.runtimeType.toString());
              return false;
            }
            return ++hops < 4;
          });
        }
        if (loc != null) {
          r.source = loc;
          r.anchorType = type;
          continue;
        }
      }
      r.locateOnly = true;
    }
  }

  /// Real occlusion: hit-tests the live render tree at the centre of each visible
  /// node (and four more points when something is on top there). A widget the app
  /// painted over it (a `Container` in a `Stack`, a floating panel) counts as
  /// covering; the kit's own overlay never does. Not hit-testable overlays
  /// (`IgnorePointer`) are invisible to this check.
  static void _hitTestOcclusion(List<_Raw> raw, Element root, RenderObject? space) {
    final appRo = root.renderObject;
    if (appRo == null) return;
    RenderObject? top = appRo;
    while (top?.parent != null) {
      top = top!.parent;
    }
    final view = top;
    if (view is! RenderView) return;
    final ancestor = (space != null && space.attached) ? space : null;
    bool within(RenderObject t, RenderObject anc) {
      for (RenderObject? x = t; x != null; x = x.parent) {
        if (identical(x, anc)) return true;
      }
      return false;
    }

    bool blockedAt(RenderObject n, Offset p) {
      try {
        final g = ancestor == null
            ? p
            : MatrixUtils.transformPoint(ancestor.getTransformTo(null), p);
        final result = HitTestResult();
        view.hitTest(result, position: g);
        for (final e in result.path) {
          final t = e.target;
          if (t is! RenderObject) continue;
          if (within(t, n)) return false; // the widget (or its child) is on top here
          if (!within(t, appRo)) continue; // the kit's overlay, view plumbing
          if (within(n, t)) continue; // an ancestor of the widget: not covering it
          return true; // another app widget is in front
        }
      } catch (_) {
        // unreliable here: do not claim anything
      }
      return false;
    }

    for (final r in raw) {
      final v = r.visible;
      if (v == null || r.covered) continue;
      final n = r.element.target?.renderObject;
      if (n == null || !n.attached) continue;
      if (!blockedAt(n, v.center)) continue;
      final pts = <Offset>[
        Offset(v.left + v.width * .25, v.top + v.height * .25),
        Offset(v.left + v.width * .75, v.top + v.height * .25),
        Offset(v.left + v.width * .25, v.top + v.height * .75),
        Offset(v.left + v.width * .75, v.top + v.height * .75),
      ];
      final blocked = pts.where((p) => blockedAt(n, p)).length;
      if (blocked == pts.length) {
        r.covered = true;
      } else if (blocked > 0) {
        r.partlyCovered = true;
      }
    }
  }

  /// Flutter's own accessibility label for widgets without an id, and the flag for
  /// widgets that are entirely framework-built (nothing in app source to inject
  /// into). Needs semantics to be on (the controller turns them on).
  static void _readSemantics(List<_Raw> raw) {
    for (final r in raw) {
      r.internal =
          XraySourceLocator.isAvailable &&
          r.source == null &&
          r.sem == null &&
          r.key == null &&
          r.type != 'TooltipBubble';
      if (r.sem != null || r.key != null) continue;
      try {
        RenderObject? ro = r.element.target?.renderObject;
        for (var i = 0; ro != null && i < 6; i++, ro = ro.parent) {
          final node = ro.debugSemantics;
          if (node == null) continue;
          final d = node.getSemanticsData();
          final text = [d.label, d.value, d.hint].where((s) => s.trim().isNotEmpty).join(', ');
          if (text.isNotEmpty) r.a11y = text;
          break;
        }
      } catch (_) {}
    }
  }

  /// Surface a widget starts, or null to keep the current one.
  static XrayLayer? _layerOf(Widget w) {
    if (w is InheritedWidget && w.runtimeType.toString() == '_ModalScopeStatus') {
      try {
        final route = (w as dynamic).route;
        if (route is PageRoute) return XrayLayer.page;
        final name = route.runtimeType.toString();
        if (name.contains('Dialog')) return XrayLayer.dialog;
        if (name.contains('BottomSheet')) return XrayLayer.bottomSheet;
        if (route is PopupRoute) return XrayLayer.menu;
        return XrayLayer.dialog;
      } catch (_) {
        return null;
      }
    }
    if (w is DrawerController || w is Drawer) return XrayLayer.drawer;
    if (w is SnackBar) return XrayLayer.snackbar;
    if (w is MaterialBanner) return XrayLayer.banner;
    if (w is BottomSheet) return XrayLayer.bottomSheet;
    final name = w.runtimeType.toString();
    if (name == '_MenuPanel' || name == '_Submenu') return XrayLayer.menu;
    if (name == '_TooltipBox') return XrayLayer.tooltip;
    return null;
  }

  static bool _drawerOpen(Element el, DrawerController w) {
    try {
      final scaffold = Scaffold.maybeOf(el);
      if (scaffold == null) return false;
      return w.alignment == DrawerAlignment.start
          ? scaffold.isDrawerOpen
          : scaffold.isEndDrawerOpen;
    } catch (_) {
      return false;
    }
  }

  /// A widget that reads like a screen. Positive match only (`*Page`,
  /// `*Screen`, `*View`, `*Route`; private widgets also the extra suffixes), so
  /// an unknown framework widget can never become the screen. The blocklists
  /// stay as a last line of defense (`ListView`, `PageView`, ...).
  static bool _isScreen(Widget w, String type) {
    if (!_isUserish(w, type)) return false;
    if (XrayNaming.looksLikeScreen(type)) return true;
    return type.startsWith('_') && _privateScreenSuffixes.any(type.endsWith);
  }

  /// Candidate for "the widget that directly builds a Scaffold".
  static bool _isHostCandidate(Widget w, String type) => _isUserish(w, type);

  static bool _isUserish(Widget w, String type) {
    if (type.isEmpty) return false;
    if (w is! StatelessWidget && w is! StatefulWidget) return false;
    if (_notScreens.contains(type)) return false;
    if (_frameworkPrefixes.any(type.startsWith)) return false;
    if (_frameworkSuffixes.any(type.endsWith)) return false;
    return true;
  }

  static String? _userKey(Widget w) {
    if (w.runtimeType.toString().startsWith('_')) return null;
    return _keyString(w.key);
  }

  static String? _keyString(Key? key) {
    if (key is ValueKey) {
      final v = key.value;
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  static String _wrappedType(Element semantics) {
    var result = 'Semantics';
    void find(Element e) {
      e.visitChildren((c) {
        if (result != 'Semantics') return;
        final name = XrayCatalog.normalize(c.widget.runtimeType.toString());
        if (name.isNotEmpty && !name.startsWith('_') && name != 'Semantics') {
          result = name;
        } else {
          find(c);
        }
      });
    }

    find(semantics);
    return result;
  }

  /// Label from static widget data only. Never reads typed text or controllers.
  static String? _label(Element el, String type) {
    final w = el.widget;
    if (type == 'TextField' || type == 'TextFormField' || type == 'CupertinoTextField') {
      return _inputLabel(el);
    }
    if (w is IconButton && (w.tooltip?.trim().isNotEmpty ?? false)) return w.tooltip!.trim();
    if (w is FloatingActionButton && (w.tooltip?.trim().isNotEmpty ?? false)) {
      return w.tooltip!.trim();
    }
    if (w is NavigationDestination && w.label.trim().isNotEmpty) return w.label.trim();
    if (w is Tab && (w.text?.trim().isNotEmpty ?? false)) return w.text!.trim();

    String? text;
    String? tooltip;
    String? icon;
    void walk(Element e, int d) {
      if (d > 120 || text != null) return;
      final x = e.widget;
      if (x is EditableText) return;
      if (x is Text) {
        final data = x.data?.trim() ?? x.textSpan?.toPlainText().trim() ?? '';
        if (data.isNotEmpty) {
          text = data;
          return;
        }
      } else if (x is Tooltip && tooltip == null) {
        final m = x.message?.trim();
        if (m != null && m.isNotEmpty) tooltip = m;
      } else if (x is Icon && icon == null) {
        final s = x.semanticLabel?.trim();
        if (s != null && s.isNotEmpty) {
          icon = s;
        } else if (x.icon != null) {
          icon = _iconName(x.icon!);
        }
      }
      e.visitChildren((c) => walk(c, d + 1));
    }

    walk(el, 0);
    return text ?? tooltip ?? icon;
  }

  static String? _inputLabel(Element el) {
    String? result;
    void find(Element e, int d) {
      if (d > 8 || result != null) return;
      final x = e.widget;
      if (x is EditableText) return;
      String? pick(String? a, String? b) {
        if (a != null && a.trim().isNotEmpty) return a.trim();
        if (b != null && b.trim().isNotEmpty) return b.trim();
        return null;
      }

      if (x is TextField) {
        result = pick(x.decoration?.labelText, x.decoration?.hintText);
      } else if (x is InputDecorator) {
        result = pick(x.decoration.labelText, x.decoration.hintText);
      } else if (x is CupertinoTextField) {
        result = pick(x.placeholder, null);
      }
      if (result != null) return;
      e.visitChildren((c) => find(c, d + 1));
    }

    find(el, 0);
    return result;
  }

  static String _iconName(IconData data) {
    final known = <IconData, String>{
      Icons.add: 'add',
      Icons.edit: 'edit',
      Icons.delete: 'delete',
      Icons.close: 'close',
      Icons.search: 'search',
      Icons.settings: 'settings',
      Icons.refresh: 'refresh',
      Icons.visibility: 'visibility',
      Icons.visibility_off: 'visibility_off',
      Icons.favorite: 'favorite',
      Icons.share: 'share',
      Icons.more_vert: 'more_vert',
      Icons.menu: 'menu',
      Icons.arrow_back: 'arrow_back',
      Icons.check: 'check',
      Icons.send: 'send',
      Icons.home: 'home',
    };
    return known[data] ?? 'icon';
  }

  static Rect? _bounds(Element el, RenderObject? space) {
    try {
      final ro = el.renderObject;
      if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
      final size = ro.size;
      if (size.isEmpty) return null;
      final topLeft = ro.localToGlobal(
        Offset.zero,
        ancestor: (space != null && space.attached) ? space : null,
      );
      if (topLeft.dx.isNaN || topLeft.dy.isNaN) return null;
      return topLeft & size;
    } catch (_) {
      return null;
    }
  }

  /// The part of [bounds] a user can actually see, or null when none of it is.
  ///
  /// Intersects [bounds] with every clip on the way up the render tree (scroll
  /// viewports, `ClipRect` / `ClipRRect` / `ClipPath`, a pinned sliver header's
  /// overlap) and with the screen minus [safe] (status bar, gesture bar).
  static Rect? _visibleRect(
    Element el,
    Rect bounds,
    RenderObject? space,
    Size? viewport,
    EdgeInsets safe,
  ) {
    var rect = bounds;
    if (viewport != null && viewport.width > 0 && viewport.height > 0) {
      rect = rect.intersect(safe.deflateRect(Offset.zero & viewport));
      if (_empty(rect)) return null;
    }
    try {
      final ancestor = (space != null && space.attached) ? space : null;
      RenderObject? child = el.renderObject;
      var parent = child?.parent;
      while (child != null && parent != null) {
        final clip = parent.describeApproximatePaintClip(child);
        if (clip != null) {
          final inSpace = MatrixUtils.transformRect(parent.getTransformTo(ancestor), clip);
          rect = rect.intersect(inSpace);
          if (_empty(rect)) return null;
        }
        if (identical(parent, ancestor)) break;
        child = parent;
        parent = parent.parent;
      }
    } catch (_) {
      // Measuring must never break a scan: keep what we have.
    }
    return _empty(rect) ? null : rect;
  }

  static bool _empty(Rect r) => r.width <= 0.5 || r.height <= 0.5 || r.isEmpty;

  /// [r] with the part under [occluder] removed, when the occluder covers all of
  /// it (null) or a full-width strip at its top or bottom edge (trimmed). Other
  /// overlaps are kept whole: a bar that only clips a corner is not worth hiding.
  static Rect? _subtract(Rect r, Rect occluder) {
    const e = 0.5;
    if (!r.overlaps(occluder)) return r;
    if (occluder.left <= r.left + e &&
        occluder.right >= r.right - e &&
        occluder.top <= r.top + e &&
        occluder.bottom >= r.bottom - e) {
      return null;
    }
    if (occluder.left <= r.left + e && occluder.right >= r.right - e) {
      if (occluder.top <= r.top + e) {
        final cut = Rect.fromLTRB(r.left, occluder.bottom, r.right, r.bottom);
        return _empty(cut) ? null : cut;
      }
      if (occluder.bottom >= r.bottom - e) {
        final cut = Rect.fromLTRB(r.left, r.top, r.right, occluder.top);
        return _empty(cut) ? null : cut;
      }
    }
    return r;
  }

  /// Bars that paint above the scrolling page (they can overlap it when the
  /// body extends behind them).
  static const Set<String> _barTypes = <String>{
    'AppBar',
    'BottomNavigationBar',
    'NavigationBar',
    'BottomAppBar',
  };
}

class _Tracker {
  bool consumed = false;
}

class _Raw {
  _Raw(
    this.hash,
    this.type,
    this.screen,
    this.sem,
    this.key,
    this.label,
    this.index,
    this.bounds,
    this.depth,
    this.visible,
    this.source,
    this.layer,
    this.element,
    this.scroll,
  );
  final XrayLayer layer;
  final WeakReference<Element> element;
  final (WeakReference<ScrollableState>, double)? scroll;
  bool covered = false;
  XraySourceLocation? source;
  String? anchorType;
  bool locateOnly = false;
  bool partlyCovered = false;
  String? a11y;
  bool internal = false;
  final int hash;
  final String type;
  final String screen;
  final String? sem;
  final String? key;
  final String? label;
  int index;
  final Rect bounds;
  final int depth;
  Rect? visible;
}
