// ============================================================
//  screens/zombie_detector/zombie_detector_screen.dart
//  Module 6 – Zombie Process Detector
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/glass_constants.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';

class ZombieDetectorScreen extends ConsumerWidget {
  const ZombieDetectorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor  = ref.watch(systemMonitorProvider);
    final zombies  = monitor.zombieProcesses;
    final notifier = ref.read(systemMonitorProvider.notifier);
    final theme    = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text('MODULE 6', style: theme.textTheme.labelSmall),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'ZOMBIE DETECTOR',
                style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5),
              ),
              if (zombies.isNotEmpty) ...[
                const SizedBox(width: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: GlassConstants.redFill,
                    borderRadius: GlassConstants.pillRadius,
                    border: Border.all(color: GlassConstants.borderDanger),
                  ),
                  child: Text(
                    '${zombies.length} DETECTED',
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: GlassConstants.neonRed,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 32),

          // Content
          Expanded(
            child: zombies.isEmpty
                ? _NoZombiesState()
                : ListView.separated(
                    itemCount: zombies.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: 12),
                    itemBuilder: (_, i) =>
                        _ZombieCard(
                          process: zombies[i],
                          onKill: () => notifier.terminateProcess(zombies[i].pid),
                        ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _NoZombiesState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.verified_rounded,
            size: 72,
            color: GlassConstants.neonGreen,
          ),
          const SizedBox(height: 24),
          Text(
            'ALL CLEAR',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: GlassConstants.neonGreen,
                  letterSpacing: 4,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'No zombie processes detected.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _ZombieCard extends StatelessWidget {
  final ProcessInfo process;
  final VoidCallback onKill;
  const _ZombieCard({required this.process, required this.onKill});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      borderColor: GlassConstants.borderDanger,
      backgroundColor: GlassConstants.redFill,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          const Icon(Icons.bug_report_rounded,
              color: GlassConstants.neonRed, size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(process.name,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: GlassConstants.neonRed,
                    )),
                const SizedBox(height: 4),
                Text(
                  'PID ${process.pid}  •  ${process.memoryMb.toStringAsFixed(0)} MB',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onKill,
            style: ElevatedButton.styleFrom(
              backgroundColor: GlassConstants.neonRed,
              foregroundColor: Colors.black,
            ),
            child: const Text('KILL'),
          ),
        ],
      ),
    );
  }
}
