import 'package:flutter/material.dart';

import '../core/devtools.dart';
import '../core/devtools_strings.dart';
import '../core/devtools_theme.dart';
import '../xray/ui/xray_badge_layer.dart';
import '../xray/ui/xray_sheet.dart';
import 'devtools_panel.dart';
import 'radial_menu.dart';

/// The overlay layer: Xray badges, the radial menu and the tool panel.
///
/// It lives inside its own [Overlay] (tooltips need one) which is created by
/// the wrapper, so it works even when the wrapper sits above `MaterialApp`.
class DevtoolsHud extends StatefulWidget {
  const DevtoolsHud({super.key, required this.hudKey});

  /// Key of the full-screen stack, used as Xray's coordinate space.
  final GlobalKey hudKey;

  @override
  State<DevtoolsHud> createState() => _DevtoolsHudState();
}

class _DevtoolsHudState extends State<DevtoolsHud> {
  DevtoolsTool? _openTool;

  void _openPanel(DevtoolsTool tool) => setState(() => _openTool = tool);
  void _closePanel() => setState(() => _openTool = null);

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final safe = MediaQuery.paddingOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[Devtools.network, Devtools.logger, Devtools.xray]),
      builder: (context, _) {
        final xray = Devtools.xray;
        final panelOpen = _openTool != null;
        final showCounts = Devtools.config.showBadgeCounts;
        final failed = showCounts ? Devtools.network.failedCount : 0;
        final errors = showCounts ? Devtools.logger.errorCount : 0;

        final items = <RadialMenuItem>[
          RadialMenuItem(
            id: 'network',
            icon: DevtoolsTool.network.icon,
            label: s.tabNetwork,
            badgeCount: failed,
            onTap: () => _openPanel(DevtoolsTool.network),
          ),
          RadialMenuItem(
            id: 'logs',
            icon: DevtoolsTool.logs.icon,
            label: s.tabLogs,
            badgeCount: errors,
            onTap: () => _openPanel(DevtoolsTool.logs),
          ),
          RadialMenuItem(
            id: 'db',
            icon: DevtoolsTool.db.icon,
            label: s.tabDb,
            onTap: () => _openPanel(DevtoolsTool.db),
          ),
          // Tap toggles the badge overlay; long-press opens the Xray page.
          RadialMenuItem(
            id: 'xray',
            icon: DevtoolsTool.xray.icon,
            label:
                '${s.tabXray}: ${xray.showBadges ? s.xrayQuickOn : s.xrayQuickOff}. ${s.xrayItemHint}',
            active: xray.showBadges,
            onTap: xray.toggleBadges,
            onLongPress: () => _openPanel(DevtoolsTool.xray),
          ),
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return Stack(
              key: widget.hudKey,
              textDirection: TextDirection.ltr,
              clipBehavior: Clip.none,
              children: [
                if (xray.showBadges && !panelOpen) XrayBadgeLayer(controller: xray),
                if (!panelOpen)
                  Positioned.fill(
                    child: RadialMenu(
                      items: items,
                      screenSize: size,
                      safePadding: safe,
                      initialPosition: Devtools.buttonOffset ?? Devtools.config.initialButtonOffset,
                      onPositionChanged: (p) => Devtools.buttonOffset = p,
                      openLabel: s.menuOpen,
                      closeLabel: s.menuClose,
                      mainBadgeCount: failed + errors,
                      mainActive: xray.showBadges,
                    ),
                  ),
                if (xray.selected != null && !panelOpen)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: XraySheet(
                      node: xray.selected!,
                      onCopy: xray.copyId,
                      onClose: () => xray.select(null),
                    ),
                  ),
                if (xray.lastCopied != null)
                  Positioned(
                    left: 24,
                    right: 24,
                    top: safe.top + 16,
                    child: Center(
                      child: Material(
                        key: const ValueKey<String>('devtools_xray_toast'),
                        color: t.surfaceVariant,
                        shape: StadiumBorder(side: BorderSide(color: t.success)),
                        elevation: 6,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: t.spacing.lg,
                            vertical: t.spacing.sm,
                          ),
                          child: Text(
                            s.xrayCopiedToast(xray.lastCopied!),
                            style: t.body.copyWith(color: t.success),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (panelOpen) _PanelHost(tool: _openTool!, onClose: _closePanel),
              ],
            );
          },
        );
      },
    );
  }
}

class _PanelHost extends StatelessWidget {
  const _PanelHost({required this.tool, required this.onClose});

  final DevtoolsTool tool;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => Opacity(opacity: v, child: child),
        // Own Navigator: tool pages (e.g. request detail) push inside it.
        child: ScaffoldMessenger(
          child: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => DevtoolsToolPage(tool: tool, onClose: onClose),
            ),
          ),
        ),
      ),
    );
  }
}
