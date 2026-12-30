/// Catalog of actionable widget classes Xray targets. Pure Dart so it is
/// shared by the runtime scanner and the CLI generator.
class XrayCatalog {
  const XrayCatalog._();

  /// Default actionable widgets.
  static const Set<String> defaultTargets = <String>{
    // Buttons
    'ElevatedButton', 'TextButton', 'OutlinedButton', 'FilledButton',
    'IconButton', 'FloatingActionButton', 'CupertinoButton', 'SegmentedButton',
    'PopupMenuButton', 'BackButton', 'CloseButton', 'MenuItemButton', 'SubmenuButton',
    'SnackBarAction', 'SimpleDialogOption',
    // Menu entries
    'PopupMenuItem', 'CheckedPopupMenuItem', 'DropdownMenuItem',
    // Inputs
    'TextField', 'TextFormField', 'CupertinoTextField', 'DropdownButton',
    'DropdownButtonFormField', 'DropdownMenu', 'Switch', 'CupertinoSwitch',
    'Checkbox', 'CupertinoCheckbox', 'Radio', 'Slider', 'CupertinoSlider',
    'RangeSlider',
    // Gestures
    'InkWell', 'GestureDetector', 'Dismissible', 'Draggable',
    // Tiles & navigation
    'ListTile', 'SwitchListTile', 'CheckboxListTile', 'RadioListTile',
    'ExpansionTile', 'Tab', 'NavigationDestination', 'Chip', 'ActionChip',
    'FilterChip', 'ChoiceChip', 'InputChip',
  };

  /// Controls that build gesture widgets internally; those inner widgets must
  /// not be reported again.
  static const Set<String> atomicComposites = <String>{
    'ElevatedButton',
    'TextButton',
    'OutlinedButton',
    'FilledButton',
    'IconButton',
    'FloatingActionButton',
    'CupertinoButton',
    'SegmentedButton',
    'PopupMenuButton',
    'MenuItemButton',
    'SubmenuButton',
    'SnackBarAction',
    'SimpleDialogOption',
    'PopupMenuItem',
    'CheckedPopupMenuItem',
    'BackButton',
    'CloseButton',
    'TextField',
    'TextFormField',
    'CupertinoTextField',
    'DropdownButton',
    'DropdownButtonFormField',
    'DropdownMenu',
    'Switch',
    'CupertinoSwitch',
    'Checkbox',
    'CupertinoCheckbox',
    'Radio',
    'Slider',
    'CupertinoSlider',
    'RangeSlider',
    'Tab',
    'NavigationDestination',
    'Chip',
    'ActionChip',
    'FilterChip',
    'ChoiceChip',
    'InputChip',
  };

  /// Tiles that internally build InkWell / toggles.
  static const Set<String> tileComposites = <String>{
    'ListTile',
    'SwitchListTile',
    'CheckboxListTile',
    'RadioListTile',
    'ExpansionTile',
  };

  /// Gesture/toggle widgets created inside [tileComposites].
  static const Set<String> tileInternals = <String>{
    'InkWell',
    'GestureDetector',
    'Switch',
    'CupertinoSwitch',
    'Checkbox',
    'CupertinoCheckbox',
    'Radio',
  };

  /// Layout / plumbing widgets excluded in "all widgets" mode.
  static const Set<String> plumbing = <String>{
    'Semantics',
    'MergeSemantics',
    'ExcludeSemantics',
    'BlockSemantics',
    'IndexedSemantics',
    'KeyedSubtree',
    'Directionality',
    'MediaQuery',
    'Theme',
    'AnimatedTheme',
    'DefaultTextStyle',
    'IconTheme',
    'Builder',
    'StatefulBuilder',
    'LayoutBuilder',
    'OrientationBuilder',
    'FutureBuilder',
    'StreamBuilder',
    'ValueListenableBuilder',
    'AnimatedBuilder',
    'ListenableBuilder',
    'NotificationListener',
    'ScrollConfiguration',
    'PrimaryScrollController',
    'Focus',
    'FocusScope',
    'FocusTraversalGroup',
    'FocusTraversalOrder',
    'Shortcuts',
    'Actions',
    'FocusableActionDetector',
    'MouseRegion',
    'Listener',
    'AbsorbPointer',
    'IgnorePointer',
    'MetaData',
    'RepaintBoundary',
    'CustomPaint',
    'ClipRect',
    'ClipRRect',
    'ClipOval',
    'ClipPath',
    'PhysicalModel',
    'PhysicalShape',
    'Transform',
    'CompositedTransformTarget',
    'CompositedTransformFollower',
    'FractionalTranslation',
    'RotatedBox',
    'Opacity',
    'AnimatedOpacity',
    'Offstage',
    'Visibility',
    'TickerMode',
    'KeepAlive',
    'AutomaticKeepAlive',
    'SliverToBoxAdapter',
    'SafeArea',
    'Padding',
    'Align',
    'Center',
    'SizedBox',
    'ConstrainedBox',
    'UnconstrainedBox',
    'FractionallySizedBox',
    'LimitedBox',
    'OverflowBox',
    'SizedOverflowBox',
    'FittedBox',
    'AspectRatio',
    'IntrinsicWidth',
    'IntrinsicHeight',
    'Baseline',
    'Expanded',
    'Flexible',
    'Spacer',
    'Positioned',
    'PositionedDirectional',
    'Row',
    'Column',
    'Flex',
    'Wrap',
    'Stack',
    'IndexedStack',
    'ColoredBox',
    'DecoratedBox',
    'Material',
    'Scaffold',
    'ScaffoldMessenger',
    'MaterialApp',
    'CupertinoApp',
    'WidgetsApp',
    'Navigator',
    'Overlay',
    'Hero',
    'HeroControllerScope',
  };

  /// Flutter's private `.icon` subclasses mapped to their public type.
  static const Map<String, String> _privateAliases = <String, String>{
    '_ElevatedButtonWithIcon': 'ElevatedButton',
    '_TextButtonWithIcon': 'TextButton',
    '_OutlinedButtonWithIcon': 'OutlinedButton',
    '_FilledButtonWithIcon': 'FilledButton',
  };

  /// Strips generics (`<T>`), named constructors (`.icon`) and private aliases.
  static String normalize(String rawType) {
    var t = rawType.trim();
    if (t.isEmpty) return '';
    final lt = t.indexOf('<');
    if (lt != -1) t = t.substring(0, lt).trim();
    final alias = _privateAliases[t];
    if (alias != null) return alias;
    final dot = t.indexOf('.');
    if (dot != -1) t = t.substring(0, dot).trim();
    return _privateAliases[t] ?? t;
  }

  /// Whether [rawType] should be inspected / tagged.
  static bool isTarget(
    String rawType, {
    Set<String> custom = const <String>{},
    bool includeAll = false,
  }) {
    final n = normalize(rawType);
    if (n.isEmpty) return false;
    if (defaultTargets.contains(n)) return true;
    for (final c in custom) {
      if (normalize(c) == n) return true;
    }
    if (includeAll) {
      if (n.startsWith('_')) return false;
      final first = n.codeUnitAt(0);
      if (first < 65 || first > 90) return false;
      return !plumbing.contains(n);
    }
    return false;
  }
}
