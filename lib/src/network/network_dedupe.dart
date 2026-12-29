import 'dart:async';

/// Rules that keep a request from being recorded twice.
///
/// Dio and `package:http` both use `dart:io` underneath, so the global
/// `HttpOverrides` capture would see them again. Two markers prevent that:
///
/// * **Zone flag** (`package:http` wrapper): the wrapper runs `inner.send`
///   inside a zone carrying [zoneKey]; the `dart:io` layer sees it while the
///   request is opened and skips it. Nothing is sent on the wire.
/// * **Marker header** (Dio): the interceptor adds [markerHeader] to the
///   request; the `dart:io` layer removes it *before* the first byte is
///   written and skips the request, so the server never sees it.
class NetworkDedupe {
  const NetworkDedupe._();

  static const String markerHeader = 'x-devtools-kit-skip';
  static const Object zoneKey = #flutterDevtoolsKitSkip;

  /// True while the `dart:io` capture layer is installed. Wrappers only add
  /// the marker header when it is, otherwise it could leak to the server.
  static bool overridesActive = false;

  /// Whether the current zone was marked by a higher-level wrapper.
  static bool get inSkipZone => Zone.current[zoneKey] == true;

  /// Runs [body] in a zone that the `dart:io` capture layer will skip.
  static R runSkipped<R>(R Function() body) =>
      Zone.current.fork(zoneValues: <Object?, Object?>{zoneKey: true}).run(body);
}
