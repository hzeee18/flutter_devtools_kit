import 'package:flutter/material.dart';

import '../devtools_theme.dart';

/// Page frame shared by every tool and nested page: themed background, a
/// [DevtoolsAppBar] and a body.
class DevtoolsScaffold extends StatelessWidget {
  const DevtoolsScaffold({super.key, this.appBar, required this.body});

  final PreferredSizeWidget? appBar;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DevtoolsTheme.of(context).background,
      appBar: appBar,
      body: body,
    );
  }
}
