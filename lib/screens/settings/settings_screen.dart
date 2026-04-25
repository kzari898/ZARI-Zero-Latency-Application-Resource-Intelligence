// ============================================================
//  screens/settings/settings_screen.dart
//  Module 8 – Settings
// ============================================================

import 'package:flutter/material.dart';

import '../../core/constants/glass_constants.dart';
import '../../widgets/glass_card.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('MODULE 8', style: theme.textTheme.labelSmall),
          const SizedBox(height: 4),
          Text(
            'SETTINGS',
            style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5),
          ),
          const SizedBox(height: 32),
          GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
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
                  value: false,
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Version info
          Center(
            child: Text(
              'Z.A.R.I. v1.0.0  •  Flutter 3.35',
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

  const _SettingRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: GlassConstants.cyanFill,
            borderRadius: GlassConstants.smallRadius,
          ),
          child: Icon(icon, size: 18, color: GlassConstants.neonCyan),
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
          activeThumbColor: GlassConstants.neonCyan,
        ),
      ],
    );
  }
}
