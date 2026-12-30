import 'package:flutter/material.dart';

import '../core/devtools.dart';
import '../core/devtools_strings.dart';
import '../core/ui/ui.dart';
import '../db/db_tab.dart';
import '../logs/ui/logs_tab.dart';
import '../network/sim/ui/network_sim_tab.dart';
import '../network/ui/network_tab.dart';
import '../router/ui/router_tab.dart';
import '../xray/ui/xray_tab.dart';

/// The tools of the kit, in menu order.
enum DevtoolsTool {
  network(Icons.swap_vert_circle_outlined),
  logs(Icons.receipt_long_outlined),
  db(Icons.storage_outlined),
  xray(Icons.center_focus_strong_outlined),
  router(Icons.alt_route),
  simulation(Icons.network_check);

  const DevtoolsTool(this.icon);
  final IconData icon;

  String label(DevtoolsStrings s) => switch (this) {
    DevtoolsTool.network => s.tabNetwork,
    DevtoolsTool.logs => s.tabLogs,
    DevtoolsTool.db => s.tabDb,
    DevtoolsTool.xray => s.tabXray,
    DevtoolsTool.router => s.tabRouter,
    DevtoolsTool.simulation => s.tabSimulation,
  };
}

/// Full page of a single tool: AppBar with a close button that returns to the
/// app. Tool-internal screens (e.g. request detail) are pushed on top.
class DevtoolsToolPage extends StatelessWidget {
  const DevtoolsToolPage({super.key, required this.tool, required this.onClose});

  final DevtoolsTool tool;
  final VoidCallback onClose;

  Widget _body(BuildContext context) {
    switch (tool) {
      case DevtoolsTool.network:
        return NetworkTab(store: Devtools.network);
      case DevtoolsTool.logs:
        return LogsTab(
          logger: Devtools.logger,
          consoleCapture: Devtools.consoleCapture,
          onConsoleCaptureChanged: Devtools.setConsoleCapture,
          onShare: Devtools.config.onShare,
        );
      case DevtoolsTool.db:
        throw StateError('DB uses DbPage'); // handled in build()
      case DevtoolsTool.xray:
        return XrayTab(
          controller: Devtools.xray,
          onShare: Devtools.config.onShare,
          saveSelection: Devtools.logger.saveXraySelection,
        );
      case DevtoolsTool.router:
        return RouterTab(store: Devtools.router);
      case DevtoolsTool.simulation:
        return NetworkSimTab(store: Devtools.networkSim);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (tool == DevtoolsTool.db) return DbPage(onClose: onClose);
    final s = DevtoolsStrings.of(context);
    return DevtoolsScaffold(
      appBar: DevtoolsAppBar(
        title: tool.label(s),
        onBack: onClose,
        backKey: const ValueKey<String>('devtools_panel_close'),
      ),
      body: _body(context),
    );
  }
}
