// ============================================================
//  screens/safety_monitor/safety_monitor_screen.dart
//  Module 7 – Safety Monitor
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/glass_constants.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/status_indicator.dart';

class SafetyMonitorScreen extends ConsumerWidget {
  const SafetyMonitorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor = ref.watch(systemMonitorProvider);
    final safety  = monitor.safetyState;
    final theme   = Theme.of(context);

    final isBlocked = safety.isBlocked;
    final accent    = isBlocked ? GlassConstants.neonRed : GlassConstants.neonGreen;

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('MODULE 7', style: theme.textTheme.labelSmall),
                  const SizedBox(height: 4),
                  Text(
                    'SAFETY MONITOR',
                    style: theme.textTheme.headlineLarge
                        ?.copyWith(letterSpacing: 5),
                  ),
                ],
              ),
              StatusIndicator(
                status: isBlocked
                    ? SystemStatus.blocked
                    : SystemStatus.running,
                label: isBlocked ? 'PRE-LOAD BLOCKED' : 'ALL CLEAR',
              ),
            ],
          ),
          const SizedBox(height: 32),

          // Safety card
          GlassCard(
            borderColor: isBlocked
                ? GlassConstants.borderDanger
                : GlassConstants.borderSuccess,
            backgroundColor: isBlocked
                ? GlassConstants.redFill
                : GlassConstants.greenFill,
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isBlocked
                          ? Icons.shield_outlined
                          : Icons.shield_rounded,
                      color: accent,
                      size: 32,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        isBlocked
                            ? 'SAFETY PROTOCOL ACTIVE'
                            : 'SYSTEM WITHIN SAFE PARAMETERS',
                        style: theme.textTheme.headlineMedium
                            ?.copyWith(color: accent, letterSpacing: 2),
                      ),
                    ),
                  ],
                ),
                if (isBlocked && safety.message.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    safety.message,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 13,
                      color: GlassConstants.neonRed,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Readings
          Row(
            children: [
              Expanded(
                child: GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('TEMPERATURE', style: theme.textTheme.labelSmall),
                      const SizedBox(height: 8),
                      Text(
                        safety.currentTemp != null
                            ? '${safety.currentTemp!.toStringAsFixed(1)} °C'
                            : 'N/A',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: (safety.currentTemp ?? 0) > 40
                              ? GlassConstants.neonRed
                              : GlassConstants.neonCyan,
                        ),
                      ),
                      Text('Threshold: 40 °C',
                          style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('BATTERY', style: theme.textTheme.labelSmall),
                      const SizedBox(height: 8),
                      Text(
                        safety.currentBattery != null
                            ? '${safety.currentBattery!.toStringAsFixed(0)} %'
                            : 'N/A',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: (safety.currentBattery ?? 100) < 20
                              ? GlassConstants.neonRed
                              : GlassConstants.neonGreen,
                        ),
                      ),
                      Text('Threshold: 20 %',
                          style: theme.textTheme.bodyMedium),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
