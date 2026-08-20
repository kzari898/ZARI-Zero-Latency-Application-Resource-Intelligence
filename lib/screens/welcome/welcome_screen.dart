// ============================================================
//  screens/welcome/welcome_screen.dart
//  ZARI – Light vibrant welcome page v2
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../widgets/glass_card.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final size  = MediaQuery.sizeOf(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Stack(
        children: [
          // ── Gradient backdrop ────────────────────────────
          Positioned(
            top: -120, left: -80,
            child: Container(
              width: 500, height: 500,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: GlassConstants.neonViolet.withValues(alpha: isDark ? 0.18 : 0.12),
              ),
            ),
          ),
          Positioned(
            bottom: -80, right: -60,
            child: Container(
              width: 400, height: 400,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: GlassConstants.neonCyan.withValues(alpha: isDark ? 0.15 : 0.10),
              ),
            ),
          ),
          Positioned(
            top: size.height * 0.5, left: size.width * 0.4,
            child: Container(
              width: 250, height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: GlassConstants.neonPink.withValues(alpha: isDark ? 0.10 : 0.07),
              ),
            ),
          ),

          // ── Main content ────────────────────────────────
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Row(
                  children: [
                    // Left: branding
                    Expanded(
                      flex: 6,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _LogoMark(),
                          const SizedBox(height: 36),

                          Text(
                            'WELCOME TO',
                            style: theme.textTheme.labelSmall?.copyWith(
                              letterSpacing: 4,
                              color: GlassConstants.neonViolet,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ShaderMask(
                            shaderCallback: (bounds) =>
                                GlassConstants.cyanGradient.createShader(bounds),
                            child: Text(
                              'ZARI',
                              style: theme.textTheme.displayLarge?.copyWith(
                                color: Colors.white,
                                letterSpacing: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Zero-latency Application Resource Intelligence',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'A premium desktop intelligence platform for system insight, '
                            'ML-powered prediction and resource safety.',
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
                            ),
                          ),
                          const SizedBox(height: 28),

                          // Feature chips
                          Wrap(
                            spacing: 10, runSpacing: 10,
                            children: const [
                              _Chip(icon: Icons.psychology_rounded,   label: 'AI Inference',   color: GlassConstants.neonViolet),
                              _Chip(icon: Icons.memory_rounded,       label: 'RAM Control',    color: GlassConstants.neonCyan),
                              _Chip(icon: Icons.shield_rounded,       label: 'Safety Guard',   color: GlassConstants.neonRed),
                              _Chip(icon: Icons.receipt_long_rounded, label: 'Activity Logs',  color: GlassConstants.neonAmber),
                              _Chip(icon: Icons.eco_rounded,          label: 'Green Mode',     color: GlassConstants.neonGreen),
                              _Chip(icon: Icons.schedule_rounded,     label: 'Scheduler',      color: Color(0xFFFF4DAD)),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 40),

                    // Right: action card
                    Expanded(
                      flex: 4,
                      child: GlassCard(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'GET STARTED',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Sign in to your account or create a new one.',
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 28),

                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () => context.go(AppRoutes.signIn),
                                icon: const Icon(Icons.login_rounded, size: 18),
                                label: const Text('SIGN IN'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => context.go(AppRoutes.createAccount),
                                icon: const Icon(Icons.person_add_rounded, size: 18),
                                label: const Text('CREATE ACCOUNT'),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1C1F3A) : GlassConstants.violetFill,
                                borderRadius: GlassConstants.smallRadius,
                                border: Border.all(color: (isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderPrimary).withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.info_outline_rounded, size: 14, color: GlassConstants.neonViolet),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Uses Firebase for secure authentication.',
                                      style: TextStyle(
                                        fontFamily: 'JetBrainsMono',
                                        fontSize: 10, letterSpacing: 0.5,
                                        color: GlassConstants.neonViolet,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Logo mark ─────────────────────────────────────────────────
class _LogoMark extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72, height: 72,
      decoration: BoxDecoration(
        gradient: GlassConstants.cyanGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: GlassConstants.accentShadow,
      ),
      alignment: Alignment.center,
      child: const Text(
        'Z',
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 40, fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ── Feature chip ──────────────────────────────────────────────
class _Chip extends StatelessWidget {
  final IconData icon;
  final String   label;
  final Color    color;
  const _Chip({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 8),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 10, letterSpacing: 1.5,
              color: color, fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
