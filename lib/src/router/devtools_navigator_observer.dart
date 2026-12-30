import 'package:flutter/widgets.dart';

import '../core/devtools.dart';
import 'router_store.dart';

/// Add this to the Navigator(s) you want to inspect.
///
/// ```dart
/// MaterialApp(
///   navigatorObservers: [DevtoolsNavigatorObserver()],
///   // go_router: GoRouter(observers: [DevtoolsNavigatorObserver()], ...)
/// )
/// ```
///
/// It records push / pop / replace / remove into a capped history and keeps the
/// live stack. One observer instance per Navigator; give each a distinct
/// [navigatorName] when you have nested navigators (e.g. shell routes).
///
/// While the kit is off (release builds) every callback returns immediately
/// and nothing is allocated, so it is safe to leave in place.
class DevtoolsNavigatorObserver extends NavigatorObserver {
  /// [store] defaults to the global `Devtools.router`, resolved on first use.
  DevtoolsNavigatorObserver({this.navigatorName = 'root', RouterStore? store}) : _explicit = store {
    if (Devtools.enabled) _s.registerObserver(navigatorName);
  }

  /// Label of the Navigator this observer is attached to.
  final String navigatorName;
  final RouterStore? _explicit;
  bool _registered = false;

  RouterStore get _s => _explicit ?? Devtools.router;

  /// `false` (kit off) means: do nothing. The first event after the kit turned
  /// on registers the observer, so a late-activated kit still works.
  bool get _on {
    if (!Devtools.enabled) return false;
    if (!_registered) {
      _registered = true;
      _s.registerObserver(navigatorName);
    }
    return true;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_on) _s.didPush(navigatorName, route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_on) _s.didPop(navigatorName, route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (_on) _s.didReplace(navigatorName, newRoute, oldRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_on) _s.didRemove(navigatorName, route, previousRoute);
  }
}
