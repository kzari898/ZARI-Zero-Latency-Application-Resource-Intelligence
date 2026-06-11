// ============================================================
//  screens/dashboard/dashboard_screen.dart  –  v2 (Light Premium)
//  ZARI System Overview: live metrics, RAM gauge, ML badge,
//  sparkline and a rich activity timeline.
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
  final List<double> _ramHistory = [];

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700))
      ..forward();
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() { _fadeCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final monitor = ref.watch(systemMonitorProvider);

    if (monitor.ramMetrics != null) {
      _ramHistory.add(monitor.ramMetrics!.usagePercent);
      if (_ramHistory.length > 30) _ramHistory.removeAt(0);
    }

    return ConnectivityGuard(
      child: FadeTransition(
        opacity: _fadeAnim,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 32, 32, 0),
              sliver: SliverToBoxAdapter(child: _Header()),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 0),
              sliver: SliverToBoxAdapter(child: _MetricsRow(monitor: monitor)),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 32),
              sliver: SliverToBoxAdapter(
                child: SizedBox(
                  height: 560,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Left column – gauge + sparkline
                      Expanded(
                        flex: 5,
                        child: Column(children: [
                          Expanded(child: _RamGaugeCard(monitor: monitor)),
                          const SizedBox(height: 16),
                          _SparklineCard(history: _ramHistory),
                        ]),
                      ),
                      const SizedBox(width: 20),
                      // Right column – prediction + activity
                      Expanded(
                        flex: 4,
                        child: Column(children: [
                          _InferenceBadgeCard(
                              onTap: () => context.go(AppRoutes.inference)),
                          const SizedBox(height: 16),
                          const Expanded(child: _ActivityFeed()),
                        ]),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hour  = DateTime.now().hour;
    final greeting = hour < 12 ? '🌅  GOOD MORNING'
        : hour < 17 ? '☀️  GOOD AFTERNOON' : '🌙  GOOD EVENING';
    final now  = DateTime.now();
    final time = '${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(greeting,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: GlassConstants.neonViolet, letterSpacing: 2,
                )),
            const SizedBox(height: 6),
            ShaderMask(
              shaderCallback: (b) => GlassConstants.cyanGradient.createShader(b),
              child: Text('Z.A.R.I Dashboard',
                  style: theme.textTheme.headlineLarge?.copyWith(
                    color: Colors.white, letterSpacing: 4, fontWeight: FontWeight.w800,
                  )),
            ),
            const SizedBox(height: 4),
            Text('Real-time intelligence dashboard · $time',
                style: theme.textTheme.bodyMedium),
          ],
        ),
        const Spacer(),
        _StatusPill(),
      ],
    );
  }
}

class _StatusPill extends StatefulWidget {
  @override
  State<_StatusPill> createState() => _StatusPillState();
}

class _StatusPillState extends State<_StatusPill>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Color.lerp(GlassConstants.greenFill,
              GlassConstants.neonGreen.withValues(alpha: 0.18), _ctrl.value),
          borderRadius: GlassConstants.pillRadius,
          border: Border.all(color: GlassConstants.borderSuccess, width: 1.5),
          boxShadow: [BoxShadow(
            color: GlassConstants.neonGreen.withValues(alpha: 0.20 * _ctrl.value),
            blurRadius: 12, offset: const Offset(0, 4),
          )],
        ),
        child: const StatusIndicator(
          status: SystemStatus.running,
          label: 'ZARI ACTIVE',
        ),
      ),
    );
  }
}

// ── Metrics row ───────────────────────────────────────────────
class _MetricsRow extends StatelessWidget {
  final SystemMonitorState monitor;
  const _MetricsRow({required this.monitor});

  @override
  Widget build(BuildContext context) {
    final ram = monitor.ramMetrics;
    return Row(
      children: [
        Expanded(child: MetricTile(
          label: 'RAM Used', icon: Icons.memory_rounded,
          value: ram != null ? ram.usedGb.toStringAsFixed(1) : '--', unit: 'GB',
          valueColor: _ramColor(ram?.usagePercent ?? 0),
          isHighlighted: (ram?.usagePercent ?? 0) > 80,
        )),
        const SizedBox(width: 14),
        Expanded(child: MetricTile(
          label: 'RAM Free', icon: Icons.check_circle_outline_rounded,
          value: ram != null ? ram.freeGb.toStringAsFixed(1) : '--', unit: 'GB',
          valueColor: GlassConstants.neonGreen,
        )),
        const SizedBox(width: 14),
        Expanded(child: MetricTile(
          label: 'Processes', icon: Icons.apps_rounded,
          value: monitor.processes.length.toString(),
          valueColor: GlassConstants.neonViolet,
        )),
        const SizedBox(width: 14),
        Expanded(child: MetricTile(
          label: 'Zombies', icon: Icons.bug_report_rounded,
          value: monitor.zombieProcesses.length.toString(),
          valueColor: monitor.zombieProcesses.isNotEmpty
              ? GlassConstants.neonRed : GlassConstants.neonGreen,
          isHighlighted: monitor.zombieProcesses.isNotEmpty,
        )),
      ],
    );
  }

  Color _ramColor(double pct) {
    if (pct > 85) return GlassConstants.neonRed;
    if (pct > 65) return GlassConstants.neonAmber;
    return GlassConstants.neonViolet;
  }
}

// ── RAM circular gauge ────────────────────────────────────────
class _RamGaugeCard extends StatelessWidget {
  final SystemMonitorState monitor;
  const _RamGaugeCard({required this.monitor});

  @override
  Widget build(BuildContext context) {
    final ram = monitor.ramMetrics;
    final pct = ram?.usagePercent ?? 0;
    final theme = Theme.of(context);
    final gaugeColor = pct > 85 ? GlassConstants.neonRed
        : pct > 65 ? GlassConstants.neonAmber
        : GlassConstants.neonViolet;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: GlassConstants.borderWeak, width: 1.5),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: gaugeColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.memory_rounded, color: gaugeColor, size: 18),
              ),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('RAM UTILISATION', style: theme.textTheme.labelSmall),
                Text('Live monitor', style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11)),
              ]),
            ],
          ),
          const SizedBox(height: 20),
          Center(
            child: CircularPercentIndicator(
              radius: 95,
              lineWidth: 14,
              percent: (pct / 100).clamp(0.0, 1.0),
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${pct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 26,
                        fontWeight: FontWeight.w800, color: gaugeColor,
                      )),
                  Text('IN USE', style: theme.textTheme.labelSmall?.copyWith(fontSize: 9)),
                ],
              ),
              progressColor: gaugeColor,
              backgroundColor: gaugeColor.withValues(alpha: 0.10),
              circularStrokeCap: CircularStrokeCap.round,
              animation: true, animationDuration: 800,
            ),
          ),
          const SizedBox(height: 20),
          if (ram != null) ...[
            _RamBar(label: 'Used',      value: ram.usedGb,      total: ram.totalGb, color: gaugeColor),
            const SizedBox(height: 8),
            _RamBar(label: 'Available', value: ram.availableGb, total: ram.totalGb, color: GlassConstants.neonGreen),
            const SizedBox(height: 8),
            _RamBar(label: 'Total',     value: ram.totalGb,     total: ram.totalGb, color: GlassConstants.neonCyan),
          ],
        ],
      ),
    );
  }
}

class _RamBar extends StatelessWidget {
  final String label;
  final double value, total;
  final Color  color;
  const _RamBar({required this.label, required this.value,
    required this.total, required this.color});

  @override
  Widget build(BuildContext context) {
    final pct = (value / total).clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(width: 68,
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
        Expanded(
          child: ClipRRect(
            borderRadius: GlassConstants.pillRadius,
            child: LinearProgressIndicator(
              value: pct, minHeight: 7,
              backgroundColor: color.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text('${value.toStringAsFixed(1)} GB',
            style: TextStyle(fontFamily: 'JetBrainsMono',
                fontSize: 11, color: color, fontWeight: FontWeight.w700)),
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
    final spots = List.generate(history.length,
            (i) => FlSpot(i.toDouble(), history[i]));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: GlassConstants.borderWeak, width: 1.5),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.show_chart_rounded, size: 14, color: GlassConstants.neonViolet),
            const SizedBox(width: 8),
            Text('RAM TREND', style: Theme.of(context).textTheme.labelSmall),
            const Spacer(),
            Text('${history.length} samples',
                style: const TextStyle(fontFamily: 'JetBrainsMono',
                    fontSize: 9, color: GlassConstants.textMuted)),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 70,
            child: LineChart(LineChartData(
              gridData: const FlGridData(show: false),
              titlesData: const FlTitlesData(show: false),
              borderData: FlBorderData(show: false),
              minY: 0, maxY: 100,
              lineBarsData: [
                LineChartBarData(
                  spots: spots, isCurved: true,
                  gradient: const LinearGradient(
                    colors: [GlassConstants.neonViolet, GlassConstants.neonCyan],
                  ),
                  barWidth: 2.5,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      colors: [
                        GlassConstants.neonViolet.withValues(alpha: 0.15),
                        GlassConstants.neonCyan.withValues(alpha: 0.03),
                      ],
                      begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ],
            )),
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
    const appName    = 'Chrome';
    const confidence = 0.91;
    final shouldPreload = confidence >= 0.85;
    final accentColor = shouldPreload ? GlassConstants.neonGreen : GlassConstants.neonCyan;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: shouldPreload
                ? [const Color(0xFFDFF9F3), Colors.white]
                : [GlassConstants.violetFill, Colors.white],
            begin: Alignment.topLeft, end: Alignment.bottomRight,
          ),
          borderRadius: GlassConstants.largeRadius,
          border: Border.all(
            color: shouldPreload ? GlassConstants.borderSuccess : GlassConstants.borderPrimary,
            width: 1.5,
          ),
          boxShadow: shouldPreload ? GlassConstants.successShadow : GlassConstants.accentShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.psychology_rounded, color: accentColor, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Text('ML PREDICTION', style: theme.textTheme.labelSmall),
                ]),
                if (shouldPreload) _PreloadBadge(),
              ],
            ),
            const SizedBox(height: 16),
            Text(appName,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: accentColor, fontWeight: FontWeight.w800,
                )),
            const SizedBox(height: 4),
            Text('Predicted next application to launch',
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            Row(children: [
              Text('${(confidence * 100).toStringAsFixed(1)}%',
                  style: TextStyle(fontFamily: 'JetBrainsMono',
                      fontSize: 14, fontWeight: FontWeight.w700, color: accentColor)),
              const SizedBox(width: 8),
              Expanded(child: ClipRRect(
                borderRadius: GlassConstants.pillRadius,
                child: LinearProgressIndicator(
                  value: confidence, minHeight: 6,
                  backgroundColor: accentColor.withValues(alpha: 0.10),
                  valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                ),
              )),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Icon(Icons.open_in_new_rounded, size: 12, color: accentColor),
              const SizedBox(width: 6),
              Text('TAP TO VIEW FULL INFERENCE',
                  style: theme.textTheme.labelSmall?.copyWith(color: accentColor)),
            ]),
          ],
        ),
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
  late AnimationController _ctrl;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 1000))..repeat(reverse: true);
  }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Color.lerp(GlassConstants.greenFill,
              GlassConstants.neonGreen.withValues(alpha: 0.28), _ctrl.value),
          borderRadius: GlassConstants.pillRadius,
          border: Border.all(color: GlassConstants.borderSuccess),
          boxShadow: [BoxShadow(
            color: GlassConstants.neonGreen.withValues(alpha: 0.20 * _ctrl.value),
            blurRadius: 8,
          )],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bolt_rounded, size: 11, color: GlassConstants.neonGreen),
            SizedBox(width: 4),
            Text('PRE-LOAD', style: TextStyle(fontFamily: 'JetBrainsMono',
                fontSize: 9, fontWeight: FontWeight.w800,
                letterSpacing: 1.5, color: GlassConstants.neonGreen)),
          ],
        ),
      ),
    );
  }
}

// ── Activity feed (live) ──────────────────────────────────────
class _ActivityFeed extends ConsumerWidget {
  const _ActivityFeed();

  /// Build a live list of activity items from the current monitor state.
  List<_AI> _buildItems(SystemMonitorState monitor) {
    final items = <_AI>[];
    final ram = monitor.ramMetrics;

    // ── Safety state ─────────────────────────────────────────
    if (monitor.safetyState.isBlocked) {
      final reason = monitor.safetyState.reason == SafetyReason.temperature
          ? 'Temp ${monitor.safetyState.currentTemp?.toStringAsFixed(1)}°C – safety blocked'
          : 'Battery ${monitor.safetyState.currentBattery?.toStringAsFixed(0)}% – safety blocked';
      items.add(_AI(Icons.shield_rounded, reason, 'now', GlassConstants.neonRed));
    } else {
      items.add(_AI(Icons.shield_rounded, 'Safety check passed – all systems nominal', 'live', GlassConstants.neonGreen));
    }

    // ── RAM warning ──────────────────────────────────────────
    if (ram != null) {
      if (ram.usagePercent > 80) {
        items.add(_AI(
          Icons.memory_rounded,
          'HIGH RAM: ${ram.usedGb.toStringAsFixed(1)} GB used (${ram.usagePercent.toStringAsFixed(0)}%)',
          'live',
          GlassConstants.neonRed,
        ));
      } else {
        items.add(_AI(
          Icons.memory_rounded,
          'RAM OK: ${ram.usedGb.toStringAsFixed(1)} / ${ram.totalGb.toStringAsFixed(0)} GB used',
          'live',
          GlassConstants.neonCyan,
        ));
      }
    }

    // ── Zombie processes ─────────────────────────────────────
    final zombies = monitor.zombieProcesses;
    if (zombies.isNotEmpty) {
      for (final z in zombies.take(2)) {
        items.add(_AI(
          Icons.bug_report_rounded,
          'Zombie detected: ${z.name} (PID ${z.pid})',
          'live',
          GlassConstants.neonAmber,
        ));
      }
      if (zombies.length > 2) {
        items.add(_AI(
          Icons.bug_report_rounded,
          '+${zombies.length - 2} more zombie processes',
          'live',
          GlassConstants.neonAmber,
        ));
      }
    } else {
      items.add(_AI(Icons.bug_report_rounded, 'No zombie processes detected', 'live', GlassConstants.neonGreen));
    }

    // ── Top 3 processes by memory ────────────────────────────
    final top = [...monitor.processes]
      ..sort((a, b) => b.memoryMb.compareTo(a.memoryMb));
    for (final p in top.take(3)) {
      final mem = p.memoryMb >= 1024
          ? '${(p.memoryMb / 1024).toStringAsFixed(1)} GB'
          : '${p.memoryMb} MB';
      items.add(_AI(
        Icons.apps_rounded,
        '${p.name}  ·  $mem  ·  CPU ${p.cpuPercent.toStringAsFixed(1)}%',
        'live',
        GlassConstants.neonViolet,
      ));
    }

    // ── Prediction blocked? ───────────────────────────────────
    if (monitor.isPredictionBlocked) {
      items.add(_AI(Icons.schedule_rounded, 'Inference blocked by schedule window', 'live', GlassConstants.neonAmber));
    }

    return items;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor = ref.watch(systemMonitorProvider);
    final theme   = Theme.of(context);
    final items   = _buildItems(monitor);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: GlassConstants.borderWeak, width: 1.5),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: GlassConstants.violetFill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.timeline_rounded,
                  size: 14, color: GlassConstants.neonViolet),
            ),
            const SizedBox(width: 10),
            Text('LIVE ACTIVITY', style: theme.textTheme.labelSmall),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: GlassConstants.greenFill,
                borderRadius: GlassConstants.pillRadius,
                border: Border.all(color: GlassConstants.borderSuccess.withValues(alpha: 0.5)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 6, color: GlassConstants.neonGreen),
                  SizedBox(width: 5),
                  Text('LIVE',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono', fontSize: 9,
                      color: GlassConstants.neonGreen, fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    )),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Expanded(
            child: items.isEmpty
                ? const Center(
                    child: Text('Waiting for system data…',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 11,
                        color: GlassConstants.textMuted,
                      )),
                  )
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, i) => _ActivityRow(
                      item: items[i],
                      isLast: i == items.length - 1,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _AI {
  final IconData icon;
  final String text, time;
  final Color color;
  const _AI(this.icon, this.text, this.time, this.color);
}

class _ActivityRow extends StatelessWidget {
  final _AI  item;
  final bool isLast;
  const _ActivityRow({required this.item, required this.isLast});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline track
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 26, height: 26,
                  decoration: BoxDecoration(
                    color: item.color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(item.icon, size: 12, color: item.color),
                ),
                if (!isLast)
                  Expanded(child: Center(
                    child: Container(width: 1.5, color: GlassConstants.borderWeak),
                  )),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Content
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: GlassConstants.textPrimary,
                      fontWeight: FontWeight.w500,
                    )),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 5, height: 5,
                        decoration: BoxDecoration(
                          color: item.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(item.time,
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono', fontSize: 9,
                          color: GlassConstants.textMuted, letterSpacing: 0.5,
                        )),
                    ],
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