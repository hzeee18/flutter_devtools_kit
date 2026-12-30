import '../../core/devtools_strings.dart';
import '../xray_models.dart';

/// Localized names of the surfaces Xray groups widgets by.
extension XrayLayerLabel on XrayLayer {
  String label(DevtoolsStrings s) => switch (this) {
    XrayLayer.dialog => s.xrayLayerDialog,
    XrayLayer.bottomSheet => s.xrayLayerSheet,
    XrayLayer.menu => s.xrayLayerMenu,
    XrayLayer.drawer => s.xrayLayerDrawer,
    XrayLayer.snackbar => s.xrayLayerSnackbar,
    XrayLayer.banner => s.xrayLayerBanner,
    XrayLayer.tooltip => s.xrayLayerTooltip,
    XrayLayer.page => s.xrayLayerPage,
  };
}

/// Group title of a node in the inventory.
String xrayGroupLabel(DevtoolsStrings s, XrayNode n) =>
    n.covered ? s.xrayLayerCovered : n.layer.label(s);
