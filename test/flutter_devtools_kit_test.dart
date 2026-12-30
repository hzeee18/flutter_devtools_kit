import 'package:flutter_devtools_kit/flutter_devtools_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('public API is exported from the package barrel', () {
    // Compile-time check mostly: referencing every public entry point.
    expect(Devtools.network, isA<NetworkStore>());
    expect(Devtools.logger, isA<DevtoolsLogger>());
    expect(Devtools.xray, isA<XrayController>());
    expect(DevtoolsDioInterceptor(), isNotNull);
    expect(DevtoolsHttpClient, isNotNull);
    expect(DbLens.registry, isNotNull);
    expect(DevtoolsTool.values, hasLength(6));
    expect(Devtools.router, isA<RouterStore>());
    expect(DevtoolsNavigatorObserver, isNotNull);
    expect(const RouterInspectorConfig().maxHistory, 200);
  });

  test('Devtools.isActive honours enabled, release and allowInRelease', () {
    addTearDown(Devtools.reset);
    expect(Devtools.isActive(enabled: false), isFalse);
    expect(Devtools.isActive(enabled: true), isTrue); // tests run in debug
    Devtools.debugReleaseModeOverride = true;
    expect(Devtools.isActive(enabled: true), isFalse);
    expect(Devtools.isActive(enabled: true, allowInRelease: true), isTrue);
  });
}
