// ============================================================
//  screens/shell/app_shell.dart
//  ZARI – Light vibrant shell v2
//  White sidebar with colored pill indicators + soft blob bg
// ============================================================

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../services/system_monitor.dart';
import '../../services/green_mode_service.dart';
import '../../services/cloud_sync_manager.dart';
import '../../widgets/safety_overlay.dart';

class _NavItem {
  final String   route;
  final IconData icon;
  final IconData activeIcon;
  final String   label;
  final Color    accentColor;
  const _NavItem({
    required this.route,
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.accentColor = GlassConstants.neonViolet,
  });
}

const List<_NavItem> _navItems = [
  _NavItem(route: AppRoutes.dashboard,  icon: Icons.dashboard_outlined,    activeIcon: Icons.dashboard_rounded,    label: 'Dashboard',  accentColor: GlassConstants.neonViolet),
  _NavItem(route: AppRoutes.ramManager, icon: Icons.memory_outlined,       activeIcon: Icons.memory_rounded,       label: 'RAM',        accentColor: GlassConstants.neonCyan),
  _NavItem(route: AppRoutes.inference,  icon: Icons.psychology_outlined,   activeIcon: Icons.psychology_rounded,   label: 'Inference',  accentColor: Color(0xFFFF4DAD)),
  _NavItem(route: AppRoutes.zombie,     icon: Icons.bug_report_outlined,   activeIcon: Icons.bug_report_rounded,   label: 'Zombie',     accentColor: GlassConstants.neonAmber),
  _NavItem(route: AppRoutes.safety,     icon: Icons.shield_outlined,       activeIcon: Icons.shield_rounded,       label: 'Safety',     accentColor: GlassConstants.neonRed),
  _NavItem(route: AppRoutes.logs,       icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long_rounded, label: 'Logs',       accentColor: GlassConstants.neonViolet),
  _NavItem(route: AppRoutes.greenMode,  icon: Icons.eco_outlined,          activeIcon: Icons.eco_rounded,          label: 'Green',      accentColor: GlassConstants.neonGreen),
  _NavItem(route: AppRoutes.scheduler,  icon: Icons.schedule_outlined,     activeIcon: Icons.schedule_rounded,     label: 'Schedule',   accentColor: GlassConstants.neonCyan),
  _NavItem(route: AppRoutes.profile,    icon: Icons.person_outlined,       activeIcon: Icons.person_rounded,       label: 'Profile',    accentColor: GlassConstants.neonViolet),
  _NavItem(route: AppRoutes.settings,   icon: Icons.settings_outlined,     activeIcon: Icons.settings_rounded,     label: 'Settings',   accentColor: GlassConstants.textMuted),
  _NavItem(route: AppRoutes.chatbot,    icon: Icons.smart_toy_outlined,    activeIcon: Icons.smart_toy_rounded,    label: 'Assistant',  accentColor: GlassConstants.neonCyan),
];

// ══════════════════════════════════════════════════════════════
class AppShell extends ConsumerWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor   = ref.watch(systemMonitorProvider);
    final greenMode = ref.watch(greenModeProvider);
    final syncState = ref.watch(cloudSyncProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0D0E1A) : GlassConstants.scaffoldBg,
      body: Stack(
        children: [
          // Soft animated blob background
          _BlobBackground(greenMode: greenMode),

          Row(
            children: [
              _ZariNavigationRail(),
              // Subtle divider
              Container(width: 1, color: GlassConstants.borderWeak),
              Expanded(child: child),
            ],
          ),

          // Safety overlay
          if (monitor.safetyState.isBlocked)
            SafetyProtocolOverlay(message: monitor.safetyState.message),

          // Scheduler blocked banner
          if (monitor.isPredictionBlocked)
            Positioned(
              top: 0, left: 89, right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: GlassConstants.violetFill,
                  border: const Border(
                    bottom: BorderSide(color: GlassConstants.borderPrimary, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: GlassConstants.neonViolet.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.schedule_rounded, size: 13, color: GlassConstants.neonViolet),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'SCHEDULER: Prediction & preloading paused for this time window.',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 10,
                        letterSpacing: 0.8, color: GlassConstants.neonViolet,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Auto-recovery sync & 5-second readable notification banner
          if (syncState.status == SyncStatus.syncing || syncState.showSyncNotification)
            Positioned(
              top: monitor.isPredictionBlocked ? 36 : 0,
              left: 89, right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: syncState.status == SyncStatus.syncing
                      ? GlassConstants.cyanFill
                      : (syncState.status == SyncStatus.error
                          ? GlassConstants.redFill
                          : GlassConstants.greenFill),
                  border: Border(
                    bottom: BorderSide(
                      color: syncState.status == SyncStatus.syncing
                          ? GlassConstants.neonCyan
                          : (syncState.status == SyncStatus.error
                              ? GlassConstants.neonRed
                              : GlassConstants.neonGreen),
                      width: 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    if (syncState.status == SyncStatus.syncing)
                      const SizedBox(
                        width: 12, height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2, color: GlassConstants.neonCyan),
                      )
                    else
                      Icon(
                        syncState.status == SyncStatus.error
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 14,
                        color: syncState.status == SyncStatus.error
                            ? GlassConstants.neonRed
                            : GlassConstants.neonGreen,
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        syncState.status == SyncStatus.syncing
                            ? 'CLOUD SYNC: Auto-recovering & syncing ${syncState.totalUnsynced} pending local records to Firestore...'
                            : (syncState.lastMessage ?? 'Cloud sync completed successfully.'),
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 11,
                          letterSpacing: 0.6,
                          color: syncState.status == SyncStatus.syncing
                              ? GlassConstants.neonCyan
                              : (syncState.status == SyncStatus.error
                                  ? GlassConstants.neonRed
                                  : GlassConstants.neonGreen),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => ref.read(cloudSyncProvider.notifier).dismissNotification(),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: syncState.status == SyncStatus.syncing
                              ? GlassConstants.neonCyan
                              : (syncState.status == SyncStatus.error
                                  ? GlassConstants.neonRed
                                  : GlassConstants.neonGreen),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
    final isDark      = Theme.of(context).brightness == Brightness.dark;

    int selectedIndex = _navItems.indexWhere((item) => location.startsWith(item.route));
    if (selectedIndex == -1) selectedIndex = 0;

    return Container(
      width: 88,
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF14162A).withValues(alpha: 0.92)
            : Colors.white.withValues(alpha: 0.85),
        border: Border(right: BorderSide(
          color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
        )),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6C47FF).withValues(alpha: 0.06),
            blurRadius: 32,
            offset: const Offset(4, 0),
          ),
        ],
      ),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Column(
            children: [
              const SizedBox(height: 20),

              // ── Logo mark ────────────────────────────────
              AnimatedContainer(
                duration: const Duration(milliseconds: 600),
                width: 50, height: 50,
                decoration: BoxDecoration(
                  gradient: isGreenMode
                      ? GlassConstants.preloadGradient
                      : GlassConstants.cyanGradient,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: GlassConstants.accentShadow,
                ),
                alignment: Alignment.center,
                child: Text(
                  'Z',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontSize: 28, fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'ZARI',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono', fontSize: 8,
                  letterSpacing: 2.5, fontWeight: FontWeight.w700,
                  color: GlassConstants.neonViolet,
                ),
              ),

              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Divider(color: GlassConstants.borderWeak, height: 1),
              ),
              const SizedBox(height: 12),

              // ── Nav items ─────────────────────────────────
              Expanded(
                child: ListView.builder(
                  itemCount: _navItems.length,
                  padding: const EdgeInsets.only(bottom: 8),
                  itemBuilder: (_, i) {
                    final item     = _navItems[i];
                    final isActive = i == selectedIndex;
                    final accent   = item.accentColor;

                    return _NavRailItem(
                      item: item, isActive: isActive, accent: accent,
                      onTap: () => context.go(item.route),
                    );
                  },
                ),
              ),

              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  'v2.0',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono', fontSize: 8,
                    letterSpacing: 1.5, color: GlassConstants.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavRailItem extends StatefulWidget {
  final _NavItem     item;
  final bool         isActive;
  final Color        accent;
  final VoidCallback onTap;
  const _NavRailItem({
    required this.item, required this.isActive,
    required this.accent, required this.onTap,
  });
  @override
  State<_NavRailItem> createState() => _NavRailItemState();
}

class _NavRailItemState extends State<_NavRailItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double>   _scale;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 150));
    _scale = Tween<double>(begin: 1.0, end: 1.08)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final active  = widget.isActive;
    final accent  = widget.accent;
    final isDark  = Theme.of(context).brightness == Brightness.dark;

    final iconColor = active
        ? accent
        : (_hovered
            ? (isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary)
            : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted));

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) { setState(() => _hovered = true);  _ctrl.forward(); },
      onExit:  (_) { setState(() => _hovered = false); _ctrl.reverse(); },
      child: GestureDetector(
        onTap: widget.onTap,
        child: ScaleTransition(
          scale: _scale,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active
                  ? accent.withValues(alpha: 0.10)
                  : (_hovered
                      ? (isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : GlassConstants.scaffoldBg)
                      : Colors.transparent),
              borderRadius: GlassConstants.smallRadius,
              border: active
                  ? Border(left: BorderSide(color: accent, width: 3))
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  active ? widget.item.activeIcon : widget.item.icon,
                  color: iconColor, size: 22,
                ),
                const SizedBox(height: 4),
                Text(
                  widget.item.label.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 8, letterSpacing: 0.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: iconColor,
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

// ── Blob background (light pastel blobs on white) ─────────────
class _BlobBackground extends StatefulWidget {
  final bool greenMode;
  const _BlobBackground({this.greenMode = false});
  @override
  State<_BlobBackground> createState() => _BlobBackgroundState();
}

class _BlobBackgroundState extends State<_BlobBackground>
    with TickerProviderStateMixin {
  late final List<AnimationController> _controllers;
  late final List<Animation<Offset>>   _positions;

  static const _blobRadii = [350.0, 280.0, 220.0, 200.0];
  static const _beginX    = [0.05, 0.7,  0.45, 0.15];
  static const _beginY    = [0.05, 0.2,  0.75, 0.65];

  @override
  void initState() {
    super.initState();
    final rng = math.Random(42);
    _controllers = List.generate(4, (i) => AnimationController(
      vsync: this,
      duration: Duration(seconds: widget.greenMode ? 50 + i * 12 : 14 + i * 5),
    )..repeat(reverse: true));

    _positions = List.generate(4, (i) {
      final endX = (_beginX[i] + (rng.nextDouble() - 0.5) * 0.45).clamp(0.0, 1.0);
      final endY = (_beginY[i] + (rng.nextDouble() - 0.5) * 0.45).clamp(0.0, 1.0);
      return Tween<Offset>(
        begin: Offset(_beginX[i], _beginY[i]),
        end: Offset(endX, endY),
      ).animate(CurvedAnimation(parent: _controllers[i], curve: Curves.easeInOut));
    });
  }

  @override
  void dispose() {
    for (final c in _controllers) { c.dispose(); }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Dark blob colours are more saturated/deeper for visibility on dark bg
    final blobColors = isDark
        ? const [
            Color(0x456C47FF),
            Color(0x3500C9FF),
            Color(0x3000D4A8),
            Color(0x38FF4DAD),
          ]
        : const [
            Color(0x306C47FF),
            Color(0x2800C9FF),
            Color(0x2800D4A8),
            Color(0x28FF4DAD),
          ];

    return Positioned.fill(
      child: Stack(
        children: [
          // Base background
          Container(
            color: isDark ? const Color(0xFF0D0E1A) : GlassConstants.scaffoldBg,
          ),

          // Animated soft blobs
          ...List.generate(4, (i) => AnimatedBuilder(
            animation: _positions[i],
            builder: (_, __) => Positioned.fill(
              child: FractionalTranslation(
                translation: _positions[i].value,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    width: _blobRadii[i] * 2,
                    height: _blobRadii[i] * 2,
                    decoration: BoxDecoration(
                      color: blobColors[i],
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          )),

          // Blur pass to smear blobs
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }
}