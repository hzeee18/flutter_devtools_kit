import 'package:db_lens/db_lens.dart';
import 'package:flutter/material.dart';

import '../core/devtools_strings.dart';
import '../core/ui/ui.dart';
import 'db_lens_bridge.dart';

/// The DB page.
///
/// With at least one registered source it lands the user directly in the
/// db_lens full-page browser (no sheet chrome, no second close control);
/// closing the browser returns to the app via [onClose]. With no registered
/// source it shows a small page with a hint instead.
class DbPage extends StatefulWidget {
  const DbPage({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<DbPage> createState() => _DbPageState();
}

class _DbPageState extends State<DbPage> {
  late final bool _hasSources = DbLens.registry.getSources().isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_hasSources) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        // The kit already applied the release guard.
        await DbLensBridge.openBrowser(context);
        if (mounted) widget.onClose();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasSources) {
      // Blank while the browser page slides in; it is never seen for long.
      return const DevtoolsScaffold(body: SizedBox.expand());
    }
    final s = DevtoolsStrings.of(context);
    return DevtoolsScaffold(
      appBar: DevtoolsAppBar(
        title: s.tabDb,
        onBack: widget.onClose,
        backKey: const ValueKey<String>('devtools_panel_close'),
      ),
      body: SafeArea(
        child: DevtoolsEmptyState(
          key: const ValueKey<String>('devtools_db_hint'),
          message: s.dbHintRegister,
          icon: Icons.storage_outlined,
        ),
      ),
    );
  }
}
