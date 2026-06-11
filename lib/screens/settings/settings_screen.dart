// ============================================================
//  screens/settings/settings_screen.dart
//  Module 8 – Settings
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/green_mode_service.dart';
import '../../services/system_monitor.dart';
import '../../services/theme_service.dart';
import '../../widgets/glass_card.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme      = Theme.of(context);
    final isGreenOn  = ref.watch(greenModeProvider);
    final themeMode  = ref.watch(themeModeProvider).value ?? ThemeMode.light;
    final isDark     = themeMode == ThemeMode.dark;

    // Local state tracked via a ValueNotifier-style ref trick
    bool autoRamClear = false;

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Removed Module Label
          const SizedBox(height: 4),
          Text(
            'SETTINGS',
            style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5),
          ),
          const SizedBox(height: 32),

          // ── General settings card ────────────────────────
          GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                _SettingRow(
                  icon: Icons.dark_mode_rounded,
                  label: 'Dark Mode',
                  subtitle: isDark ? 'Dark theme active' : 'Light theme active',
                  accentColor: GlassConstants.neonViolet,
                  value: isDark,
                  onChanged: (_) =>
                      ref.read(themeModeProvider.notifier).toggle(),
                ),
                const Divider(height: 24),
                _SettingRow(
                  icon: Icons.notifications_outlined,
                  label: 'Inference Notifications',
                  subtitle: 'Alert when confidence > 85%',
                  value: true,
                  onChanged: (_) {},
                ),
                const Divider(height: 24),
                _SettingRow(
                  icon: Icons.cloud_sync_outlined,
                  label: 'Auto Cloud Sync',
                  subtitle: 'Sync behavioral logs every 15 minutes',
                  value: true,
                  onChanged: (_) {},
                ),
                const Divider(height: 24),
                _SettingRow(
                  icon: Icons.shield_outlined,
                  label: 'Safety Protocol',
                  subtitle: 'Block pre-loading on high temp / low battery',
                  value: true,
                  onChanged: (_) {},
                ),
                const Divider(height: 24),
                _SettingRow(
                  icon: Icons.memory_outlined,
                  label: 'Auto RAM Clear',
                  subtitle: 'Clear standby RAM when usage > 85%',
                  accentColor: GlassConstants.neonGreen,
                  value: autoRamClear,
                  onChanged: (_) async {
                    final notifier = ref.read(systemMonitorProvider.notifier);
                    final ok = await notifier.clearStandbyRam();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ok
                              ? '✅ Standby RAM cleared successfully.'
                              : '❌ RAM clear failed — try as Administrator.'),
                          backgroundColor: ok
                              ? GlassConstants.neonGreen.withValues(alpha: 0.9)
                              : GlassConstants.neonRed.withValues(alpha: 0.9),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Green Mode shortcut card ──────────────────────
          GlassCard(
            borderColor: isGreenOn
                ? GlassConstants.borderSuccess
                : GlassConstants.borderMedium,
            backgroundColor: isGreenOn
                ? GlassConstants.greenFill
                : GlassConstants.cardBackground,
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isGreenOn
                        ? GlassConstants.neonGreen.withValues(alpha: 0.15)
                        : GlassConstants.cyanFill,
                    borderRadius: GlassConstants.smallRadius,
                  ),
                  child: Icon(
                    isGreenOn ? Icons.eco_rounded : Icons.eco_outlined,
                    size: 18,
                    color: isGreenOn ? GlassConstants.neonGreen : GlassConstants.neonCyan,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Green Mode', style: theme.textTheme.bodyLarge),
                      Text(
                        isGreenOn
                            ? 'Energy saving ON – polling every 15 s'
                            : 'Full performance – polling every 3 s',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                // Quick toggle
                Switch(
                  value: isGreenOn,
                  onChanged: (_) =>
                      ref.read(greenModeProvider.notifier).toggle(),
                  activeThumbColor: GlassConstants.neonGreen,
                  activeTrackColor: GlassConstants.neonGreen.withValues(alpha: 0.25),
                ),
                const SizedBox(width: 4),
                // Navigate to full screen
                IconButton(
                  icon: const Icon(Icons.open_in_new_rounded,
                      size: 16, color: GlassConstants.neonCyan),
                  onPressed: () => context.go(AppRoutes.greenMode),
                  tooltip: 'Open Green Mode',
                  style: IconButton.styleFrom(
                    backgroundColor: GlassConstants.cyanFill,
                    padding: const EdgeInsets.all(6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── Schedule shortcut card ─────────────────────────
          GlassCard(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: GlassConstants.violetFill,
                    borderRadius: GlassConstants.smallRadius,
                  ),
                  child: const Icon(Icons.schedule_rounded, size: 18, color: GlassConstants.neonViolet),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Prediction Scheduler', style: theme.textTheme.bodyLarge),
                      Text('Define time windows to pause AI inference', style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => context.go(AppRoutes.scheduler),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                  label: const Text('MANAGE'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GlassConstants.neonViolet,
                    foregroundColor: const Color(0xFF06070F),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Version info
          Center(
            child: Text(
              'ZARI v1.0.0  •  Flutter 3.35',
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                color: GlassConstants.neonCyan,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? accentColor;

  const _SettingRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final accent = accentColor ?? GlassConstants.neonCyan;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.10),
            borderRadius: GlassConstants.smallRadius,
          ),
          child: Icon(icon, size: 18, color: accent),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: theme.textTheme.bodyLarge),
              Text(subtitle, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: accent,
          activeTrackColor: accent.withValues(alpha: 0.25),
        ),
      ],
    );
  }
}
