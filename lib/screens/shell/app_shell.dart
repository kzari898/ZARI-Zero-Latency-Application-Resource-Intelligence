// ============================================================
//  screens/shell/app_shell.dart
//  ZARI – shell v3
//  Flat ground, one-accent sidebar rail, status banners.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../services/system_monitor.dart';
import '../../services/green_mode_service.dart';
import '../../services/cloud_sync_manager.dart';
import '../../widgets/safety_overlay.dart';
import '../../core/motion/motion.dart';

class _NavItem {
  final String   route;
  final IconData icon;
  final IconData activeIcon;
  final String   label;
  const _NavItem({
    required this.route,
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

const List<_NavItem> _navItems = [
  _NavItem(route: AppRoutes.dashboard,  icon: Icons.dashboard_outlined,    activeIcon: Icons.dashboard_rounded,    label: 'Dashboard'),
  _NavItem(route: AppRoutes.ramManager, icon: Icons.memory_outlined,       activeIcon: Icons.memory_rounded,       label: 'RAM'),
  _NavItem(route: AppRoutes.inference,  icon: Icons.psychology_outlined,   activeIcon: Icons.psychology_rounded,   label: 'Inference'),
  _NavItem(route: AppRoutes.zombie,     icon: Icons.bug_report_outlined,   activeIcon: Icons.bug_report_rounded,   label: 'Zombie'),
  _NavItem(route: AppRoutes.safety,     icon: Icons.shield_outlined,       activeIcon: Icons.shield_rounded,       label: 'Safety'),
  _NavItem(route: AppRoutes.logs,       icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long_rounded, label: 'Logs'),
  _NavItem(route: AppRoutes.greenMode,  icon: Icons.eco_outlined,          activeIcon: Icons.eco_rounded,          label: 'Green'),
  _NavItem(route: AppRoutes.scheduler,  icon: Icons.schedule_outlined,     activeIcon: Icons.schedule_rounded,     label: 'Schedule'),
  _NavItem(route: AppRoutes.profile,    icon: Icons.person_outlined,       activeIcon: Icons.person_rounded,       label: 'Profile'),
  _NavItem(route: AppRoutes.settings,   icon: Icons.settings_outlined,     activeIcon: Icons.settings_rounded,     label: 'Settings'),
  _NavItem(route: AppRoutes.chatbot,    icon: Icons.smart_toy_outlined,    activeIcon: Icons.smart_toy_rounded,    label: 'Assistant'),
];

const double _railWidth = 88;

// Opaque status tint, so a banner over content never shows it through.
Color _tint(BuildContext context, Color c) =>
    Color.alphaBlend(c.withValues(alpha: 0.14), Theme.of(context).scaffoldBackgroundColor);

// ══════════════════════════════════════════════════════════════
class AppShell extends ConsumerWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor   = ref.watch(systemMonitorProvider);
    final syncState = ref.watch(cloudSyncProvider);

    final syncColor = switch (syncState.status) {
      SyncStatus.syncing => GlassConstants.neonCyan,
      SyncStatus.error   => GlassConstants.neonRed,
      _                  => GlassConstants.neonGreen,
    };

    return Scaffold(
      body: Stack(
        children: [
          Row(
            children: [
              _ZariNavigationRail(),
              Expanded(child: child),
            ],
          ),

          // Safety overlay
          if (monitor.safetyState.isBlocked)
            SafetyProtocolOverlay(message: monitor.safetyState.message),

          // Scheduler blocked banner
          if (monitor.isPredictionBlocked)
            Positioned(
              top: 0, left: _railWidth, right: 0,
              child: _Banner(
                color: GlassConstants.neonViolet,
                leading: const Icon(Icons.schedule_rounded, size: 14, color: GlassConstants.neonViolet),
                text: 'Scheduler: prediction and preloading are paused for this time window.',
              ),
            ),

          // Auto-recovery sync & 5-second readable notification banner
          if (syncState.status == SyncStatus.syncing || syncState.showSyncNotification)
            Positioned(
              top: monitor.isPredictionBlocked ? 36 : 0,
              left: _railWidth, right: 0,
              child: _Banner(
                color: syncColor,
                leading: syncState.status == SyncStatus.syncing
                    ? SizedBox(
                        width: 12, height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2, color: syncColor),
                      )
                    : Icon(
                        syncState.status == SyncStatus.error
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 14, color: syncColor,
                      ),
                text: syncState.status == SyncStatus.syncing
                    ? 'Cloud sync: recovering and syncing ${syncState.totalUnsynced} pending local records to Firestore…'
                    : (syncState.lastMessage ?? 'Cloud sync completed successfully.'),
                onClose: () => ref.read(cloudSyncProvider.notifier).dismissNotification(),
              ),
            ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final Color color;
  final Widget leading;
  final String text;
  final VoidCallback? onClose;
  const _Banner({required this.color, required this.leading, required this.text, this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        color: _tint(context, color),
        border: Border(bottom: BorderSide(color: color.withValues(alpha: 0.5))),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (onClose != null)
            IconButton(
              onPressed: onClose,
              tooltip: 'Dismiss',
              iconSize: 16,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close_rounded, color: color),
            ),
        ],
      ),
    );
  }
}

// ── Navigation rail ───────────────────────────────────────────
class _ZariNavigationRail extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location    = GoRouterState.of(context).matchedLocation;
    final isGreenMode = ref.watch(greenModeProvider);
    final theme       = Theme.of(context);
    final scheme      = theme.colorScheme;

    int selectedIndex = _navItems.indexWhere((item) => location.startsWith(item.route));
    if (selectedIndex == -1) selectedIndex = 0;

    return Container(
      width: _railWidth,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(right: BorderSide(color: scheme.outline)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 20),

          // ── Logo mark (turns green in Green Mode) ──────
          Tooltip(
            message: isGreenMode ? 'ZARI · Green Mode on' : 'ZARI',
            child: AnimatedContainer(
              duration: Motion.of(context, const Duration(milliseconds: 400)),
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: isGreenMode ? GlassConstants.neonGreen : GlassConstants.neonViolet,
                borderRadius: GlassConstants.defaultRadius,
              ),
              alignment: Alignment.center,
              child: Text(
                'Z',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontSize: 24, color: Colors.white,
                ),
              ),
            ),
          ),

          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Divider(height: 1),
          ),
          const SizedBox(height: 8),

          // ── Nav items: one highlight slides to the selected page ──
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: Builder(builder: (context) {
                final extent = _NavRailItem.extent(context);
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: Motion.of(context, Motion.slide),
                      curve: Motion.travel,
                      top: selectedIndex * extent + 2,
                      left: 10, right: 10, height: extent - 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: GlassConstants.smallRadius,
                        ),
                      ),
                    ),
                    Column(
                      children: [
                        for (var i = 0; i < _navItems.length; i++)
                          _NavRailItem(
                            item: _navItems[i],
                            isActive: i == selectedIndex,
                            onTap: () => context.go(_navItems[i].route),
                          ),
                      ],
                    ),
                  ],
                );
              }),
            ),
          ),

          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text('v2.0', style: theme.textTheme.labelSmall),
          ),
        ],
      ),
    );
  }
}

class _NavRailItem extends StatefulWidget {
  final _NavItem     item;
  final bool         isActive;
  final VoidCallback onTap;
  const _NavRailItem({required this.item, required this.isActive, required this.onTap});

  /// Row height (icon + label + padding), grown with the user's text size.
  static double extent(BuildContext context) =>
      48 + MediaQuery.textScalerOf(context).scale(10.5 * 1.1);
  @override
  State<_NavRailItem> createState() => _NavRailItemState();
}

class _NavRailItemState extends State<_NavRailItem> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = widget.isActive;

    final fg = active
        ? scheme.primary
        : (_hovered ? scheme.onSurface : scheme.onSurfaceVariant);

    return Semantics(
      button: true,
      selected: active,
      label: widget.item.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit:  (_) => setState(() { _hovered = false; _pressed = false; }),
        child: GestureDetector(
          onTapDown:   (_) => setState(() => _pressed = true),
          onTapCancel: ()  => setState(() => _pressed = false),
          onTapUp:     (_) => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.96 : 1.0,
            duration: Motion.of(context, Motion.press),
            child: AnimatedContainer(
              duration: Motion.of(context, _hovered ? Motion.hoverIn : Motion.hoverOut),
              height: _NavRailItem.extent(context) - 4,
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              // The active fill is the sliding highlight behind the items; hover gets a faint one.
              decoration: BoxDecoration(
                color: !active && _hovered ? scheme.onSurface.withValues(alpha: 0.05) : Colors.transparent,
                borderRadius: GlassConstants.smallRadius,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedScale(
                    scale: active ? 1.08 : 1,
                    duration: Motion.of(context, Motion.slide),
                    curve: Motion.enterCurve,
                    child: Icon(active ? widget.item.activeIcon : widget.item.icon, color: fg, size: 22),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.item.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      height: 1.1,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
