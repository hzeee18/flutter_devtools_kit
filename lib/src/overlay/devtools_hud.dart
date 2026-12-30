import 'package:flutter/material.dart';

import '../core/devtools.dart';
import '../core/devtools_strings.dart';
import '../core/devtools_theme.dart';
import '../xray/ui/xray_badge_layer.dart';
import '../xray/ui/xray_locate_overlay.dart';
import '../xray/ui/xray_sheet.dart';
import 'devtools_panel.dart';
import 'draggable_float.dart';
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
    // The kit is mounted ABOVE MaterialApp, so nothing here inherits the
    // shortcuts and actions WidgetsApp installs. Text fields still receive
    // typing, because that arrives through the IME as editing values, but
    // every key-driven edit — Backspace above all — is an Intent with no
    // Action to run, and silently does nothing. Re-install the defaults.
    return Shortcuts(
      shortcuts: WidgetsApp.defaultShortcuts,
      child: DefaultTextEditingShortcuts(
        child: Actions(actions: WidgetsApp.defaultActions, child: _buildHud(context, s, t, safe)),
      ),
    );
  }

  Widget _buildHud(BuildContext context, DevtoolsStrings s, DevtoolsTheme t, EdgeInsets safe) {
    return ListenableBuilder(
      // The HUD only cares about "is there anything red?" (a flag that flips
      // rarely), not about every captured entry, plus the Xray state.
      listenable: Listenable.merge(<Listenable>[
        Devtools.network.hasFailures,
        Devtools.xray,
        Devtools.networkSim.active,
      ]),
      builder: (context, _) {
        final xray = Devtools.xray;
        final panelOpen = _openTool != null;
        // While a widget is highlighted on the live app the Xray page is kept
        // (offstage, state intact) and everything else steps aside.
        final locating = xray.locating != null;
        final showCounts = Devtools.config.showBadgeCounts;
        // Only failed requests are worth flagging. Logs always have entries, so
        // a badge there would be on permanently and mean nothing.
        final failed = showCounts && Devtools.network.hasFailures.value ? 1 : 0;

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
          RadialMenuItem(
            id: 'router',
            icon: DevtoolsTool.router.icon,
            label: s.tabRouter,
            onTap: () => _openPanel(DevtoolsTool.router),
          ),
          RadialMenuItem(
            id: 'simulation',
            icon: DevtoolsTool.simulation.icon,
            label: s.tabSimulation,
            active: Devtools.networkSim.active.value,
            onTap: () => _openPanel(DevtoolsTool.simulation),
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
                if (xray.showBadges && !panelOpen && !locating)
                  RepaintBoundary(child: XrayBadgeLayer(controller: xray)),
                if (!panelOpen && !locating)
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: RadialMenu(
                        items: items,
                        screenSize: size,
                        safePadding: safe,
                        initialPosition:
                            Devtools.buttonOffset ?? Devtools.config.initialButtonOffset,
                        onPositionChanged: (p) => Devtools.buttonOffset = p,
                        openLabel: s.menuOpen,
                        closeLabel: s.menuClose,
                        mainActive: xray.showBadges || Devtools.networkSim.active.value,
                      ),
                    ),
                  ),
                if (xray.selected != null && !panelOpen && !locating)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: XraySheet(
                      node: xray.selected!,
                      onCopy: xray.copyId,
                      onClose: () => xray.select(null),
                      picked: xray.isPicked(xray.selected!),
                      pickCount: xray.pickCount,
                      onTogglePick: () => xray.togglePick(xray.selected!),
                      onLocate: () => xray.locate(xray.selected!),
                    ),
                  ),
                if (xray.pickCount > 0 && !panelOpen && !locating)
                  DraggableFloat(
                    screen: size,
                    safe: safe,
                    size: const Size(_PickChip.width, _PickChip.height),
                    position: Devtools.pickChipOffset,
                    onMoved: (p) => Devtools.pickChipOffset = p,
                    // Bottom centre above the gesture bar: never over the AppBar.
                    defaultPosition: (screen, safe, box) => Offset(
                      (screen.width - box.width) / 2,
                      screen.height - safe.bottom - box.height - t.spacing.xl,
                    ),
                    child: _PickChip(
                      count: xray.pickCount,
                      onOpen: () => _openPanel(DevtoolsTool.xray),
                      onClear: xray.clearPicks,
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
                if (panelOpen)
                  _PanelHost(
                    key: const ValueKey<String>('devtools_panel_host'),
                    tool: _openTool!,
                    onClose: _closePanel,
                    hidden: locating,
                  ),
                if (locating)
                  Positioned.fill(
                    child: XrayLocateOverlay(controller: xray, fromPanel: panelOpen),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Compact "N selected" indicator: check glyph + count and a small clear button.
/// The drawn pill is small; each button keeps a 44px touch target. The full
/// wording is the tooltip / semantics label. Draggable via `DraggableFloat`.
class _PickChip extends StatelessWidget {
  const _PickChip({required this.count, required this.onOpen, required this.onClear});

  static const double width = 96;
  static const double height = 44;

  final int count;
  final VoidCallback onOpen;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final s = DevtoolsStrings.of(context);
    final t = DevtoolsTheme.of(context);
    final label = s.xraySelectedCount(count);
    return Center(
      child: Material(
        key: const ValueKey<String>('devtools_xray_pick_chip'),
        color: t.surfaceVariant,
        shape: StadiumBorder(side: BorderSide(color: t.success)),
        elevation: 6,
        child: SizedBox(
          height: 30,
          child: OverflowBox(
            maxHeight: height,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Tooltip(
                  message: label,
                  child: Semantics(
                    button: true,
                    label: label,
                    child: InkWell(
                      key: const ValueKey<String>('devtools_xray_pick_chip_open'),
                      customBorder: const StadiumBorder(),
                      onTap: onOpen,
                      child: SizedBox(
                        width: 48,
                        height: height,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_circle_outline, size: 14, color: t.success),
                            SizedBox(width: t.spacing.xs),
                            Text(
                              '$count',
                              style: t.label.copyWith(
                                color: t.success,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 44,
                  height: height,
                  child: IconButton(
                    key: const ValueKey<String>('devtools_xray_pick_chip_clear'),
                    tooltip: s.xrayClearSelection,
                    padding: EdgeInsets.zero,
                    iconSize: 14,
                    color: t.textSecondary,
                    onPressed: onClear,
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PanelHost extends StatelessWidget {
  const _PanelHost({super.key, required this.tool, required this.onClose, this.hidden = false});

  final DevtoolsTool tool;
  final VoidCallback onClose;

  /// Kept alive but not painted or tappable (a widget is being located).
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Offstage(
        offstage: hidden,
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
      ),
    );
  }
}
