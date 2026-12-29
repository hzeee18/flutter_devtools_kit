import 'package:flutter/material.dart';

import '../../core/devtools_theme.dart';
import '../xray_models.dart';

/// Badge colors per identifier type, taken from the theme tokens.
class XrayColors {
  const XrayColors._();

  static Color of(DevtoolsTheme t, XrayIdType type) => switch (type) {
    XrayIdType.semantics => t.success,
    XrayIdType.valueKey => t.info,
    XrayIdType.both => t.special,
    XrayIdType.missing => t.error,
  };
}
