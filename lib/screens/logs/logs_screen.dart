// ============================================================
//  screens/logs/logs_screen.dart
//  Module 4 – Behavioral Logs viewer
//  Fix: uses real Firebase UID instead of hardcoded 'demo_user'
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/constants/glass_constants.dart';
import '../../models/behavioral_log.dart';
import '../../services/firebase_service.dart';
import '../../services/sqlite_service.dart';
import '../../widgets/glass_card.dart';

// ── Provider that loads all logs for the real signed-in user ──
final _logsProvider = FutureProvider<List<BehavioralLog>>((ref) async {
  final svc = ref.read(firebaseServiceProvider);
  final uid = svc.currentUser?.uid;
  if (uid == null) return [];
  return DatabaseHelper.instance.getAllLogs(uid);
});

class LogsScreen extends ConsumerWidget {
  const LogsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(_logsProvider);
    final theme     = Theme.of(context);
    final isDark    = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ─────────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: GlassConstants.violetGradient,
                  borderRadius: GlassConstants.smallRadius,
                  boxShadow: GlassConstants.accentShadow,
                ),
                child: const Icon(Icons.receipt_long_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('BEHAVIORAL LOGS',
                      style: theme.textTheme.headlineLarge
                          ?.copyWith(letterSpacing: 5)),
                  Text('Context snapshots recorded by ZARI',
                      style: theme.textTheme.bodyMedium),
                ],
              ),
              const Spacer(),
              // Refresh button
              IconButton(
                onPressed: () => ref.invalidate(_logsProvider),
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh logs',
                style: IconButton.styleFrom(
                  backgroundColor: GlassConstants.cyanFill,
                  foregroundColor: GlassConstants.neonCyan,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // ── Stats bar (shown when logs loaded) ─────────────
          logsAsync.whenOrNull(
            data: (logs) => logs.isNotEmpty
                ? _LogsStatsBar(logs: logs, isDark: isDark)
                : const SizedBox.shrink(),
          ) ?? const SizedBox.shrink(),

          const SizedBox(height: 16),

          // ── Log list ────────────────────────────────────────
          Expanded(
            child: logsAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(
                  color: GlassConstants.neonCyan,
                ),
              ),
              error: (e, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded,
                        size: 48, color: GlassConstants.neonRed),
                    const SizedBox(height: 16),
                    Text('Error loading logs',
                        style: theme.textTheme.headlineMedium
                            ?.copyWith(color: GlassConstants.neonRed)),
                    const SizedBox(height: 8),
                    Text(e.toString(),
                        style: const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 11,
                            color: GlassConstants.neonRed)),
                  ],
                ),
              ),
              data: (logs) => logs.isEmpty
                  ? _EmptyLogsState(isDark: isDark)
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

// ── Stats summary bar ─────────────────────────────────────────
class _LogsStatsBar extends StatelessWidget {
  final List<BehavioralLog> logs;
  final bool isDark;
  const _LogsStatsBar({required this.logs, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final synced   = logs.where((l) => l.syncedToCloud).length;
    final unsynced = logs.length - synced;

    return Row(
      children: [
        _StatChip(
          icon: Icons.storage_rounded,
          label: 'TOTAL',
          value: '${logs.length}',
          color: GlassConstants.neonCyan,
        ),
        const SizedBox(width: 12),
        _StatChip(
          icon: Icons.cloud_done_rounded,
          label: 'SYNCED',
          value: '$synced',
          color: GlassConstants.neonGreen,
        ),
        const SizedBox(width: 12),
        _StatChip(
          icon: Icons.cloud_off_rounded,
          label: 'LOCAL',
          value: '$unsynced',
          color: GlassConstants.neonAmber,
        ),
      ],
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 6),
          Text('$label  ',
              style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 9,
                  color: color.withValues(alpha: 0.7))),
          Text(value,
              style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color)),
        ],
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────
class _EmptyLogsState extends StatelessWidget {
  final bool isDark;
  const _EmptyLogsState({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96, height: 96,
            decoration: BoxDecoration(
              color: GlassConstants.neonViolet.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.receipt_long_rounded,
                size: 48, color: GlassConstants.neonViolet),
          ),
          const SizedBox(height: 24),
          Text('NO LOGS YET',
              style: theme.textTheme.headlineMedium
                  ?.copyWith(color: GlassConstants.neonViolet, letterSpacing: 4)),
          const SizedBox(height: 12),
          Text(
            'ZARI records context snapshots as it learns your usage patterns.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Logs will appear here once the system starts collecting data.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: GlassConstants.cyanFill,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: GlassConstants.borderPrimary),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.info_outline_rounded, size: 14, color: GlassConstants.neonCyan),
                SizedBox(width: 8),
                Text(
                  'Logs are stored locally in SQLite and synced to Firebase.',
                  style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 10,
                      color: GlassConstants.neonCyan),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Log card ──────────────────────────────────────────────────
class _LogCard extends StatefulWidget {
  final BehavioralLog log;
  const _LogCard({required this.log});
  @override
  State<_LogCard> createState() => _LogCardState();
}

class _LogCardState extends State<_LogCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fmt   = DateFormat('dd MMM yyyy  HH:mm:ss');
    final log   = widget.log;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: _hovered
              ? GlassConstants.violetFill
              : Colors.transparent,
          borderRadius: GlassConstants.smallRadius,
        ),
        child: GlassCard(
          padding: const EdgeInsets.all(16),
          borderColor: _hovered
              ? GlassConstants.borderPrimary
              : GlassConstants.borderWeak,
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
        ),
      ),
    );
  }
}
