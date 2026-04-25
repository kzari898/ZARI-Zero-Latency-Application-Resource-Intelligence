// ============================================================
//  screens/shell/app_shell.dart
//  Main application shell – animated glassmorphic background,
//  AdaptiveNavigationRail sidebar, safety overlay injection.
// ============================================================

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../services/system_monitor.dart';
import '../../widgets/safety_overlay.dart';

// ── Nav item descriptor ───────────────────────────────────────
class _NavItem {
  final String route;
  final IconData icon;
  final IconData activeIcon;
  final String label;

  const _NavItem({
    required this.route,
    required this.icon,
    required this.activeIcon,
    required this.label,
  });
}

const List<_NavItem> _navItems = [
  _NavItem(
    route: AppRoutes.dashboard,
    icon: Icons.dashboard_outlined,
    activeIcon: Icons.dashboard_rounded,
    label: 'Dashboard',
  ),
  _NavItem(
    route: AppRoutes.ramManager,
    icon: Icons.memory_outlined,
    activeIcon: Icons.memory_rounded,
    label: 'RAM',
  ),
  _NavItem(
    route: AppRoutes.inference,
    icon: Icons.psychology_outlined,
    activeIcon: Icons.psychology_rounded,
    label: 'Inference',
  ),
  _NavItem(
    route: AppRoutes.zombie,
    icon: Icons.bug_report_outlined,
    activeIcon: Icons.bug_report_rounded,
    label: 'Zombie',
  ),
  _NavItem(
    route: AppRoutes.safety,
    icon: Icons.shield_outlined,
    activeIcon: Icons.shield_rounded,
    label: 'Safety',
  ),
  _NavItem(
    route: AppRoutes.logs,
    icon: Icons.receipt_long_outlined,
    activeIcon: Icons.receipt_long_rounded,
    label: 'Logs',
  ),
  _NavItem(
    route: AppRoutes.profile,
    icon: Icons.person_outlined,
    activeIcon: Icons.person_rounded,
    label: 'Profile',
  ),
  _NavItem(
    route: AppRoutes.settings,
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings_rounded,
    label: 'Settings',
  ),
];

// ══════════════════════════════════════════════════════════════
//  AppShell
// ══════════════════════════════════════════════════════════════
class AppShell extends ConsumerWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor = ref.watch(systemMonitorProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // ── Animated blob background ─────────────────────
          const _BlobBackground(),

          // ── Layout ───────────────────────────────────────
          Row(
            children: [
              // Navigation rail
              _ZariNavigationRail(),

              // Vertical divider
              Container(
                width: 1,
                color: GlassConstants.borderWeak,
              ),

              // Page content
              Expanded(child: child),
            ],
          ),

          // ── Safety overlay (global) ──────────────────────
          if (monitor.safetyState.isBlocked)
            SafetyProtocolOverlay(
              message: monitor.safetyState.message,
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
    final location  = GoRouterState.of(context).matchedLocation;

    int selectedIndex = _navItems.indexWhere(
          (item) => location.startsWith(item.route),
    );
    if (selectedIndex == -1) selectedIndex = 0;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          width: 88,
          color: GlassConstants.cardBackground,
          child: Column(
            children: [
              // ── Logo ─────────────────────────────────────
              const SizedBox(height: 24),
              _ZariLogo(),
              const SizedBox(height: 24),

              Container(height: 1, color: GlassConstants.borderWeak,
                  margin: const EdgeInsets.symmetric(horizontal: 12)),
              const SizedBox(height: 16),

              // ── Nav items ─────────────────────────────────
              Expanded(
                child: ListView.builder(
                  itemCount: _navItems.length,
                  itemBuilder: (_, i) {
                    final item      = _navItems[i];
                    final isActive  = i == selectedIndex;
                    return _NavRailItem(
                      item: item,
                      isActive: isActive,
                      onTap: () => context.go(item.route),
                    );
                  },
                ),
              ),

              // ── Z.A.R.I. version ─────────────────────────
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Text(
                  'v1.0',
                  style: theme.textTheme.labelSmall,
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
  final _NavItem item;
  final bool isActive;
  final VoidCallback onTap;

  const _NavRailItem({
    required this.item,
    required this.isActive,
    required this.onTap,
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
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
    );
    _scale = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme    = Theme.of(context);
    final active   = widget.isActive;
    final color    = active
        ? GlassConstants.neonCyan
        : (_hovered ? Colors.white70 : const Color(0xFF6B6F9A));

    return MouseRegion(
      onEnter: (_) {
        setState(() => _hovered = true);
        _ctrl.forward();
      },
      onExit: (_) {
        setState(() => _hovered = false);
        _ctrl.reverse();
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: ScaleTransition(
          scale: _scale,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active
                  ? GlassConstants.cyanFill
                  : Colors.transparent,
              borderRadius: GlassConstants.smallRadius,
              border: active
                  ? Border.all(color: GlassConstants.borderPrimary)
                  : null,
            ),
            child: Column(
              children: [
                Icon(
                  active ? widget.item.activeIcon : widget.item.icon,
                  color: color,
                  size: 22,
                ),
                const SizedBox(height: 4),
                Text(
                  widget.item.label.toUpperCase(),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 9,
                    letterSpacing: 0.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                    color: color,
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

// ── Z.A.R.I. logo mark ────────────────────────────────────────
class _ZariLogo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        gradient: GlassConstants.cyanGradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: GlassConstants.cardShadow,
      ),
      alignment: Alignment.center,
      child: const Text(
        'Z',
        style: TextStyle(
          fontFamily: 'Rajdhani',
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: Color(0xFF06070F),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  Animated blob background
// ══════════════════════════════════════════════════════════════
class _BlobBackground extends StatefulWidget {
  const _BlobBackground();

  @override
  State<_BlobBackground> createState() => _BlobBackgroundState();
}

class _BlobBackgroundState extends State<_BlobBackground>
    with TickerProviderStateMixin {
  late final List<AnimationController> _controllers;
  late final List<Animation<Offset>>   _positions;

  static const _blobs = [
    _BlobData(color: Color(0x3300FFD1), radius: 300, beginX: 0.1, beginY: 0.1),
    _BlobData(color: Color(0x337B61FF), radius: 250, beginX: 0.8, beginY: 0.3),
    _BlobData(color: Color(0x2239FF14), radius: 200, beginX: 0.5, beginY: 0.8),
    _BlobData(color: Color(0x22FF3B5C), radius: 180, beginX: 0.2, beginY: 0.7),
  ];

  @override
  void initState() {
    super.initState();
    final rng = math.Random(42);

    _controllers = List.generate(_blobs.length, (i) {
      return AnimationController(
        vsync: this,
        duration: Duration(seconds: 12 + i * 4),
      )..repeat(reverse: true);
    });

    _positions = List.generate(_blobs.length, (i) {
      final blob = _blobs[i];
      final endX = blob.beginX + (rng.nextDouble() - 0.5) * 0.4;
      final endY = blob.beginY + (rng.nextDouble() - 0.5) * 0.4;
      return Tween<Offset>(
        begin: Offset(blob.beginX, blob.beginY),
        end: Offset(endX.clamp(0.0, 1.0), endY.clamp(0.0, 1.0)),
      ).animate(CurvedAnimation(
        parent: _controllers[i],
        curve: Curves.easeInOut,
      ));
    });
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Stack(
        children: [
          // Deep space base
          Container(color: const Color(0xFF06070F)),

          // Blobs
          ...List.generate(_blobs.length, (i) {
            final blob = _blobs[i];
            return AnimatedBuilder(
              animation: _positions[i],
              builder: (context, _) {
                return Positioned.fill(
                  child: FractionalTranslation(
                    translation: _positions[i].value,
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
                      child: Container(
                        width: blob.radius * 2,
                        height: blob.radius * 2,
                        decoration: BoxDecoration(
                          color: blob.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          }),

          // Fine noise overlay for texture
          Positioned.fill(
            child: CustomPaint(
              painter: _NoisePainter(),
            ),
          ),
        ],
      ),
    );
  }
}

class _BlobData {
  final Color  color;
  final double radius;
  final double beginX;
  final double beginY;
  const _BlobData({
    required this.color,
    required this.radius,
    required this.beginX,
    required this.beginY,
  });
}

// Minimal noise grain painter
class _NoisePainter extends CustomPainter {
  static final _rng = math.Random(0);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withOpacity(0.012);
    for (int i = 0; i < 800; i++) {
      final x = _rng.nextDouble() * size.width;
      final y = _rng.nextDouble() * size.height;
      canvas.drawCircle(Offset(x, y), 0.5, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}