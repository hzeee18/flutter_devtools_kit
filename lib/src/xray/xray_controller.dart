import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/devtools_config.dart';
import 'xray_models.dart';
import 'xray_scanner.dart';

/// State holder for Xray: scan result, badge overlay toggle, selection.
class XrayController extends ChangeNotifier {
  XrayController({XrayConfig config = const XrayConfig()}) : _config = config {
    _showBadges = config.showBadgesInitially;
  }

  XrayConfig _config;
  bool _showBadges = false;
  XrayScanResult _result = XrayScanResult.empty();
  XrayNode? _selected;
  XrayFilter _filter = XrayFilter.all;
  String _query = '';
  String? _lastCopied;
  Timer? _timer;
  Timer? _toastTimer;

  BuildContext? Function()? _rootProvider;
  RenderObject? Function()? _spaceProvider;
  Size? Function()? _viewportProvider;

  XrayConfig get config => _config;
  bool get showBadges => _showBadges;
  XrayScanResult get result => _result;
  XrayNode? get selected => _selected;
  XrayFilter get filter => _filter;
  String get query => _query;

  /// Last copied id, cleared automatically after a short time.
  String? get lastCopied => _lastCopied;

  void configure(XrayConfig config) {
    _config = config;
    _syncTimer();
  }

  /// Wires the scan source. Called by the overlay wrapper.
  void attach({
    required BuildContext? Function() root,
    required RenderObject? Function() space,
    required Size? Function() viewport,
  }) {
    _rootProvider = root;
    _spaceProvider = space;
    _viewportProvider = viewport;
    _syncTimer();
  }

  void detach() {
    _rootProvider = null;
    _spaceProvider = null;
    _viewportProvider = null;
    _timer?.cancel();
    _timer = null;
  }

  bool get isAttached => _rootProvider != null;

  /// Scans the wrapped app now.
  void rescan() {
    final root = _rootProvider?.call();
    if (root == null) return;
    final next = XrayScanner(
      config: _config,
    ).scan(root, viewport: _viewportProvider?.call(), coordinateSpace: _spaceProvider?.call());
    if (_sameNodes(_result, next)) return;
    _result = next;
    if (_selected != null) {
      _selected = next.nodes.where((n) => n.uid == _selected!.uid).firstOrNull;
    }
    notifyListeners();
  }

  void setShowBadges(bool value) {
    if (_showBadges == value) return;
    _showBadges = value;
    if (value) rescan();
    if (!value) _selected = null;
    _syncTimer();
    notifyListeners();
  }

  void toggleBadges() => setShowBadges(!_showBadges);

  void select(XrayNode? node) {
    _selected = node;
    notifyListeners();
  }

  void setFilter(XrayFilter f) {
    _filter = f;
    notifyListeners();
  }

  void setQuery(String q) {
    _query = q;
    notifyListeners();
  }

  List<XrayNode> get visibleNodes => _result.filtered(_filter, _query);

  /// Copies [id] to the clipboard and shows a short confirmation.
  Future<void> copyId(String id) async {
    await Clipboard.setData(ClipboardData(text: id));
    _lastCopied = id;
    notifyListeners();
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 2), () {
      _lastCopied = null;
      notifyListeners();
    });
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    final interval = _config.autoRescanInterval;
    if (_showBadges && interval != null && isAttached) {
      _timer = Timer.periodic(interval, (_) => rescan());
    }
  }

  static bool _sameNodes(XrayScanResult a, XrayScanResult b) {
    if (a.nodes.length != b.nodes.length) return false;
    for (var i = 0; i < a.nodes.length; i++) {
      final x = a.nodes[i];
      final y = b.nodes[i];
      if (x.uid != y.uid || x.bounds != y.bounds || x.primaryId != y.primaryId) return false;
    }
    return true;
  }

  /// Back to defaults (used by `Devtools.reset`).
  void reset() {
    _timer?.cancel();
    _toastTimer?.cancel();
    _timer = null;
    _showBadges = false;
    _selected = null;
    _filter = XrayFilter.all;
    _query = '';
    _lastCopied = null;
    _result = XrayScanResult.empty();
    _config = const XrayConfig();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _toastTimer?.cancel();
    super.dispose();
  }
}
