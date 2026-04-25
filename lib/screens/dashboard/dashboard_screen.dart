// ============================================================
//  screens/dashboard/dashboard_screen.dart
//  Module 1 – Z.A.R.I. Dashboard
//  Live RAM gauge, top metrics row, inference badge,
//  process chart, and recent activity feed.
// ============================================================

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:percent_indicator/percent_indicator.dart';

import '../../core/guards/connectivity_guard.dart';
import '../../core/router/app_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/metric_tile.dart';
import '../../widgets/status_indicator.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;

  // Rolling RAM history for sparkline (last 20 samples)
  final List<double> _ramHistory = [];

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final monitor = ref.watch(systemMonitorProvider);
    final theme   = Theme.of(context);

    // Accumulate history
    if (monitor.ramMetrics != null) {
      _ramHistory.add(monitor.ramMetrics!.usagePercent);
      if (_ramHistory.length > 20) _ramHistory.removeAt(0);
    }

    return ConnectivityGuard(
      child: FadeTransition(
        opacity: _fadeAnim,
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ─────────────────────────────────────
              _DashboardHeader(theme: theme),
              const SizedBox(height: 32),

              // ── Top metrics row ─────────────────────────────
              _MetricsRow(monitor: monitor),
              const SizedBox(height: 24),

              // ── Main content ────────────────────────────────
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // RAM gauge + sparkline
                    Expanded(
                      flex: 3,
                      child: Column(
                        children: [
                          _RamGaugeCard(monitor: monitor),
                          const SizedBox(height: 16),
                          _SparklineCard(history: _ramHistory),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),

                    // Inference + activity
                    Expanded(
                      flex: 2,
                      child: Column(
                        children: [
                          _InferenceBadgeCard(
                            onTap: () => context.go(AppRoutes.inference),
                          ),
                          const SizedBox(height: 16),
                          const Expanded(child: _ActivityFeed()),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Dashboard header ──────────────────────────────────────────
class _DashboardHeader extends StatelessWidget {
  final ThemeData theme;
  const _DashboardHeader({required this.theme});

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'GOOD MORNING'
        : hour < 17 ? 'GOOD AFTERNOON' : 'GOOD EVENING';

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              greeting,
              style: theme.textTheme.labelSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'SYSTEM OVERVIEW',
              style: theme.textTheme.headlineLarge?.copyWith(
                letterSpacing: 5,
              ),
            ),
          ],
        ),

        // Status badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: GlassConstants.greenFill,
            borderRadius: GlassConstants.pillRadius,
            border: Border.all(color: GlassConstants.borderSuccess),
          ),
          child: const StatusIndicator(
            status: SystemStatus.running,
            label: 'Z.A.R.I. ACTIVE',
          ),
        ),
      ],
    );
  }
}

// ── Metrics row ───────────────────────────────────────────────
class _MetricsRow extends StatelessWidget {
  final SystemMonitor monitor;
  const _MetricsRow({required this.monitor});

  @override
  Widget build(BuildContext context) {
    final ram = monitor.ramMetrics;

    return Row(
      children: [
        Expanded(
          child: MetricTile(
            label: 'RAM Used',
            value: ram != null
                ? ram.usedGb.toStringAsFixed(1)
                : '--',
            unit: 'GB',
            icon: Icons.memory_rounded,
            valueColor: _ramColor(ram?.usagePercent ?? 0),
            isHighlighted: (ram?.usagePercent ?? 0) > 80,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: MetricTile(
            label: 'RAM Free',
            value: ram != null
                ? ram.freeGb.toStringAsFixed(1)
                : '--',
            unit: 'GB',
            icon: Icons.check_circle_outline_rounded,
            valueColor: GlassConstants.neonGreen,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: MetricTile(
            label: 'Processes',
            value: monitor.processes.length.toString(),
            icon: Icons.list_alt_rounded,
            valueColor: GlassConstants.neonViolet,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: MetricTile(
            label: 'Zombies',
            value: monitor.zombieProcesses.length.toString(),
            icon: Icons.bug_report_rounded,
            valueColor: monitor.zombieProcesses.isNotEmpty
                ? GlassConstants.neonRed
                : GlassConstants.neonGreen,
            isHighlighted: monitor.zombieProcesses.isNotEmpty,
          ),
        ),
      ],
    );
  }

  Color _ramColor(double pct) {
    if (pct > 85) return GlassConstants.neonRed;
    if (pct > 65) return GlassConstants.neonAmber;
    return GlassConstants.neonCyan;
  }
}

// ── RAM circular gauge ────────────────────────────────────────
class _RamGaugeCard extends StatelessWidget {
  final SystemMonitor monitor;
  const _RamGaugeCard({required this.monitor});

  @override
  Widget build(BuildContext context) {
    final ram = monitor.ramMetrics;
    final pct = ram?.usagePercent ?? 0;
    final theme = Theme.of(context);

    final gaugeColor = pct > 85
        ? GlassConstants.neonRed
        : pct > 65
        ? GlassConstants.neonAmber
        : GlassConstants.neonCyan;

    return GlassCard(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RAM UTILISATION',
            style: theme.textTheme.labelSmall,
          ),
          const SizedBox(height: 24),
          Center(
            child: CircularPercentIndicator(
              radius: 100,
              lineWidth: 12,
              percent: (pct / 100).clamp(0.0, 1.0),
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${pct.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: gaugeColor,
                    ),
                  ),
                  Text(
                    'IN USE',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
              progressColor: gaugeColor,
              backgroundColor: GlassConstants.borderWeak,
              circularStrokeCap: CircularStrokeCap.round,
              animation: true,
              animationDuration: 800,
            ),
          ),
          const SizedBox(height: 20),
          if (ram != null) ...[
            _RamBar(
              label: 'Used',
              value: ram.usedGb,
              total: ram.totalGb,
              color: gaugeColor,
            ),
            const SizedBox(height: 8),
            _RamBar(
              label: 'Available',
              value: ram.availableGb,
              total: ram.totalGb,
              color: GlassConstants.neonGreen,
            ),
          ],
        ],
      ),
    );
  }
}

class _RamBar extends StatelessWidget {
  final String label;
  final double value;
  final double total;
  final Color color;

  const _RamBar({
    required this.label,
    required this.value,
    required this.total,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (value / total).clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: GlassConstants.pillRadius,
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 6,
              backgroundColor: GlassConstants.borderWeak,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '${value.toStringAsFixed(1)} GB',
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 11,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ── Sparkline ─────────────────────────────────────────────────
class _SparklineCard extends StatelessWidget {
  final List<double> history;
  const _SparklineCard({required this.history});

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) return const SizedBox.shrink();

    final spots = List.generate(
      history.length,
          (i) => FlSpot(i.toDouble(), history[i]),
    );

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'RAM TREND (LAST 20 SAMPLES)',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 80,
            child: LineChart(
              LineChartData(
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                borderData: FlBorderData(show: false),
                minY: 0,
                maxY: 100,
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: GlassConstants.neonCyan,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: GlassConstants.neonCyan.withValues(alpha: 0.1),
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

// ── Inference badge card ──────────────────────────────────────
class _InferenceBadgeCard extends ConsumerWidget {
  final VoidCallback onTap;
  const _InferenceBadgeCard({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    // Stub: in production this would watch the last prediction provider
    const appName    = 'Chrome';
    const confidence = 0.91;
    final shouldPreload = confidence >= 0.85;

    return GlassCard(
      onTap: onTap,
      borderColor: shouldPreload
          ? GlassConstants.borderSuccess
          : GlassConstants.borderMedium,
      backgroundColor: shouldPreload
          ? GlassConstants.greenFill
          : GlassConstants.cardBackground,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('ML PREDICTION', style: theme.textTheme.labelSmall),
              if (shouldPreload)
                _PreloadBadge(),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            appName,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: shouldPreload
                  ? GlassConstants.neonGreen
                  : GlassConstants.neonCyan,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${(confidence * 100).toStringAsFixed(1)}% confidence',
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 13,
              color: shouldPreload
                  ? GlassConstants.neonGreen
                  : GlassConstants.neonCyan,
            ),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: GlassConstants.pillRadius,
            child: LinearProgressIndicator(
              value: confidence,
              minHeight: 4,
              backgroundColor: GlassConstants.borderWeak,
              valueColor: AlwaysStoppedAnimation<Color>(
                shouldPreload
                    ? GlassConstants.neonGreen
                    : GlassConstants.neonCyan,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'TAP TO VIEW FULL INFERENCE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: GlassConstants.neonCyan,
            ),
          ),
        ],
      ),
    );
  }
}

class _PreloadBadge extends StatefulWidget {
  @override
  State<_PreloadBadge> createState() => _PreloadBadgeState();
}

class _PreloadBadgeState extends State<_PreloadBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Color.lerp(
            GlassConstants.greenFill,
            GlassConstants.neonGreen.withValues(alpha: 0.25),
            _ctrl.value,
          ),
          borderRadius: GlassConstants.pillRadius,
          border: Border.all(color: GlassConstants.borderSuccess),
        ),
        child: const Text(
          'PRE-LOAD',
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: GlassConstants.neonGreen,
          ),
        ),
      ),
    );
  }
}

// ── Activity feed ─────────────────────────────────────────────
class _ActivityFeed extends StatelessWidget {
  const _ActivityFeed();

  static final _items = [
    _ActivityItem(Icons.memory_rounded,       'RAM cleared – 2.1 GB freed',   '2 min ago',   GlassConstants.neonGreen),
    _ActivityItem(Icons.psychology_rounded,   'Inference: VSCode 88.3%',       '5 min ago',   GlassConstants.neonCyan),
    _ActivityItem(Icons.bug_report_rounded,   'Zombie process terminated',     '12 min ago',  GlassConstants.neonAmber),
    _ActivityItem(Icons.cloud_sync_rounded,   'Cloud sync completed',          '18 min ago',  GlassConstants.neonViolet),
    _ActivityItem(Icons.shield_rounded,       'Safety check passed',           '24 min ago',  GlassConstants.neonGreen),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RECENT ACTIVITY', style: theme.textTheme.labelSmall),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.separated(
              itemCount: _items.length,
              separatorBuilder: (_, __) => Container(
                height: 1,
                color: GlassConstants.borderWeak,
                margin: const EdgeInsets.symmetric(vertical: 8),
              ),
              itemBuilder: (_, i) => _ActivityRow(item: _items[i]),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityItem {
  final IconData icon;
  final String text;
  final String time;
  final Color color;
  const _ActivityItem(this.icon, this.text, this.time, this.color);
}

class _ActivityRow extends StatelessWidget {
  final _ActivityItem item;
  const _ActivityRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: item.color.withValues(alpha: 0.12),
            borderRadius: GlassConstants.smallRadius,
          ),
          child: Icon(item.icon, size: 14, color: item.color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(item.text, style: theme.textTheme.bodyMedium),
        ),
        Text(
          item.time,
          style: const TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 10,
            color: Color(0xFF6B6F9A),
          ),
        ),
      ],
    );
  }
}