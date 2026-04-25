// ============================================================
//  screens/logs/logs_screen.dart
//  Module 4 – Behavioral Logs viewer
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/glass_constants.dart';
import '../../models/behavioral_log.dart';
import '../../services/sqlite_service.dart';
import '../../widgets/glass_card.dart';

// Simple FutureProvider that loads today's logs for the first user
final _logsProvider = FutureProvider<List<BehavioralLog>>((ref) async {
  // In production, pass the real userId from auth
  return DatabaseHelper.instance.getUnsyncedLogs('demo_user');
});

class LogsScreen extends ConsumerWidget {
  const LogsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(_logsProvider);
    final theme     = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('MODULE 4', style: theme.textTheme.labelSmall),
          const SizedBox(height: 4),
          Text(
            'BEHAVIORAL LOGS',
            style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5),
          ),
          const SizedBox(height: 32),
          Expanded(
            child: logsAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(
                  color: GlassConstants.neonCyan,
                ),
              ),
              error: (e, _) => Center(
                child: Text('Error: $e',
                    style: const TextStyle(color: GlassConstants.neonRed)),
              ),
              data: (logs) => logs.isEmpty
                  ? Center(
                      child: Text('No logs yet.',
                          style: theme.textTheme.bodyLarge),
                    )
                  : ListView.separated(
                      itemCount: logs.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: 8),
                      itemBuilder: (_, i) => _LogCard(log: logs[i]),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LogCard extends StatelessWidget {
  final BehavioralLog log;
  const _LogCard({required this.log});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fmt   = DateFormat('dd MMM yyyy  HH:mm:ss');
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: GlassConstants.violetFill,
              borderRadius: GlassConstants.smallRadius,
            ),
            child: const Icon(
              Icons.receipt_long_rounded,
              size: 16,
              color: GlassConstants.neonViolet,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(log.eventType, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 2),
                Text(
                  fmt.format(log.occurredAt),
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 11,
                    color: GlassConstants.neonViolet,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: log.syncedToCloud
                  ? GlassConstants.greenFill
                  : GlassConstants.redFill,
              borderRadius: GlassConstants.pillRadius,
            ),
            child: Text(
              log.syncedToCloud ? 'SYNCED' : 'LOCAL',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: log.syncedToCloud
                    ? GlassConstants.neonGreen
                    : GlassConstants.neonRed,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
