import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/devtools_config.dart';
import 'core/xray_catalog.dart';
import 'core/xray_naming.dart';
import 'xray_models.dart';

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
  };

  static const List<String> _frameworkPrefixes = <String>['Animated', 'Cupertino', 'Sliver', 'Raw'];
  static const List<String> _frameworkSuffixes = <String>[
    'Theme',
    'Scope',
    'Observer',
    'Region',
    'Indicator',
    'Builder',
    'Transition',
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
  XrayScanResult scan(BuildContext? root, {Size? viewport, RenderObject? coordinateSpace}) {
    if (root is! Element || !root.mounted) return XrayScanResult.empty();

    final raw = <_Raw>[];
    final counters = <String, int>{};

    void emit(Element el, String type, String screen, String? sem, String? key, int depth) {
      final bounds = _bounds(el, coordinateSpace, viewport);
      if (bounds == null) return;
      final counterKey = '${screen}_$type';
      final idx = (counters[counterKey] ?? 0) + 1;
      counters[counterKey] = idx;
      raw.add(_Raw(el.hashCode, type, screen, sem, key, _label(el, type), idx, bounds, depth));
    }

    void visit(
      Element el,
      int depth,
      String screen,
      String? pendingSem,
      bool inAtomic,
      bool inTile,
      _Tracker? tracker,
    ) {
      if (!el.mounted) return;
      final w = el.widget;
      if (w is Offstage && w.offstage) return;
      if (w is Visibility && !w.visible) return;

      final type = XrayCatalog.normalize(w.runtimeType.toString());
      var nextScreen = screen;
      if (_isScreen(w, type)) nextScreen = XrayNaming.screenName(type);

      if (w is Semantics) {
        final id = w.properties.identifier?.trim();
        if (id != null && id.isNotEmpty) {
          final t = _Tracker();
          el.visitChildren((c) => visit(c, depth + 1, nextScreen, id, inAtomic, inTile, t));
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

      final keyId = _userKey(w);
      final isTarget = XrayCatalog.isTarget(
        type,
        custom: config.customTargetWidgets,
        includeAll: config.includeAllWidgets,
      );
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
        emit(el, type, nextScreen, consumed, keyId, depth);
      }

      final nextAtomic = inAtomic || (isTarget && XrayCatalog.atomicComposites.contains(type));
      final nextTile = inTile || (isTarget && XrayCatalog.tileComposites.contains(type));
      el.visitChildren((c) => visit(c, depth + 1, nextScreen, pSem, nextAtomic, nextTile, tr));
    }

    visit(root, 0, 'app_screen', null, false, false, null);

    final base = raw
        .map(
          (r) => XrayNaming.buildId(
            screen: r.screen,
            widgetType: r.type,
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
          ),
      ],
    );
  }

  static bool _isScreen(Widget w, String type) {
    if (type.isEmpty) return false;
    if (w is! StatelessWidget && w is! StatefulWidget) return false;
    if (type.startsWith('_') && !_privateScreenSuffixes.any(type.endsWith)) return false;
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

  static Rect? _bounds(Element el, RenderObject? space, Size? viewport) {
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
      final rect = topLeft & size;
      if (viewport != null && viewport.width > 0 && viewport.height > 0) {
        if (!rect.overlaps(Offset.zero & viewport)) return null;
      }
      return rect;
    } catch (_) {
      return null;
    }
  }
}

class _Tracker {
  bool consumed = false;
}

class _Raw {
  const _Raw(
    this.hash,
    this.type,
    this.screen,
    this.sem,
    this.key,
    this.label,
    this.index,
    this.bounds,
    this.depth,
  );
  final int hash;
  final String type;
  final String screen;
  final String? sem;
  final String? key;
  final String? label;
  final int index;
  final Rect bounds;
  final int depth;
}
