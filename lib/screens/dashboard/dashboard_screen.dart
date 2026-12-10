// ============================================================
//  screens/dashboard/dashboard_screen.dart  –  v3
//  ZARI System Overview: live metrics, RAM gauge, live ML badge,
//  sparkline, activity timeline, pinned/blacklist apps, accuracy chart.
// ============================================================

import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/engine_status_service.dart';
import '../../services/ram_history_service.dart';
import 'package:go_router/go_router.dart';
import 'package:percent_indicator/percent_indicator.dart';

import '../../core/guards/connectivity_guard.dart';
import '../../core/router/app_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../services/system_monitor.dart';
import '../../services/app_prefs_service.dart';
import '../../services/green_mode_service.dart';
import '../../services/game_mode_service.dart';
import '../../screens/inference/feature_inference_screen.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/metric_tile.dart';
import '../../widgets/app_list_card.dart';
import '../../widgets/accuracy_chart_card.dart';
import '../../widgets/engine_pipeline_flow.dart';
import '../../widgets/page_layout.dart';
import '../../core/motion/motion.dart';
import '../../widgets/app_icon.dart';
import 'package:google_fonts/google_fonts.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  Widget build(BuildContext context) {
    final monitor = ref.watch(systemMonitorProvider);


    final prefs  = ref.watch(appPrefsProvider);
    final history = ref.watch(inferenceHistoryProvider);

    return ConnectivityGuard(
      child: PageScaffold(
        id: 'dashboard',
        header: _header(context, ref),
        sections: [
          // ── Bento: the prediction leads, RAM and warmed apps beside it ──
          SplitRow(
            flex: const [7, 5],
            breakpoint: 1040,
            children: [
              const _UpNextHero(),
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _RamGaugeCard(monitor: monitor),
                const SizedBox(height: kSectionGap),
                const _WarmAppsCard(),
              ]),
            ],
          ),
          _MetricsRow(monitor: monitor, prefs: prefs.value),
          SplitRow(
            flex: const [7, 5],
            breakpoint: 1040,
            children: const [_SparklineCard(), _ActivityFeed()],
          ),
          // ── Pinned & Blocked apps ─────────────────────────
          prefs.when(
            loading: () => const SizedBox.shrink(),
            error:   (_, __) => const SizedBox.shrink(),
            data: (p) => SplitRow(
              breakpoint: 860,
              children: [
                AppListCard(
                  title: 'PINNED APPS',
                  subtitle: 'Always pre-loaded into RAM',
                  icon: Icons.push_pin_rounded,
                  color: GlassConstants.neonGreen,
                  apps: p.pinnedApps,
                  excludedApps: p.blacklistedApps,
                  onAdd:    (a) => ref.read(appPrefsProvider.notifier).addPinned(a),
                  onRemove: (a) => ref.read(appPrefsProvider.notifier).removePinned(a),
                ),
                AppListCard(
                  title: 'BLOCKED APPS',
                  subtitle: 'Never pre-loaded (ignored by AI)',
                  icon: Icons.block_rounded,
                  color: GlassConstants.neonRed,
                  apps: p.blacklistedApps,
                  excludedApps: p.pinnedApps,
                  onAdd:    (a) => ref.read(appPrefsProvider.notifier).addBlacklisted(a),
                  onRemove: (a) => ref.read(appPrefsProvider.notifier).removeBlacklisted(a),
                ),
              ],
            ),
          ),
          // ── Accuracy chart ────────────────────────────────
          history.when(
            loading: () => const Skeleton(height: 220, radius: 16),
            error:   (_, __) => const SizedBox.shrink(),
            data: (records) {
              String norm(String s) {
                var n = s.trim().toLowerCase();
                if (n.endsWith('.exe')) n = n.substring(0, n.length - 4);
                return n.trim();
              }
              final blocked = (prefs.value?.blacklistedApps ?? [])
                  .map(norm)
                  .toSet();
              return AccuracyChartCard(
                records: records
                    .where((r) => !blocked.contains(norm(r.predictedApp)))
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  PageHeader _header(BuildContext context, WidgetRef ref) {
    final isGreenMode = ref.watch(greenModeProvider);
    final now  = DateTime.now();
    final greeting = now.hour < 12 ? 'Good morning'
        : now.hour < 17 ? 'Good afternoon' : 'Good evening';
    final time = '${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}';
    return PageHeader(
      eyebrow: '$greeting · $time',
      title: 'Dashboard',
      subtitle: dashboardSummary(
        ref.watch(engineStatusProvider).value,
        ref.watch(systemMonitorProvider).ramMetrics?.usagePercent,
      ),
      actions: [
        if (ref.watch(gameModeProvider).isGamingActive) const _GameModePill(),
        _EcoModePill(isGreenMode: isGreenMode),
      ],
    );
  }
}

/// One plain sentence on what ZARI is doing right now, read before any card.
String dashboardSummary(EngineStatus? st, double? ramPct) {
  final parts = <String>[];
  if (st == null || !st.isLive) {
    parts.add('The background engine is not running, so nothing is being preloaded');
  } else if (!st.safetyOk) {
    parts.add('Preloading is paused for safety${st.safetyReason == null ? '' : ' (${st.safetyReason})'}');
  } else if (st.predictedApp != null) {
    parts.add('Next likely app: ${appTitle(st.predictedApp!)} (${(100 * (st.confidence ?? 0)).toStringAsFixed(0)}%)');
    final warm = st.preloads.where((p) => p.state == 'warm' || p.state == 'warmed').length;
    if (st.preloads.isNotEmpty) parts.add('$warm of ${st.preloads.length} preloads ready');
  } else {
    parts.add('Watching your activity; no confident prediction yet');
  }
  if (ramPct != null) parts.add('RAM ${ramPct.toStringAsFixed(0)}% used');
  return parts.join(' · ');
}

/// One status-pill look for the header: tinted fill, thin border, no glow.
class _Pill extends StatelessWidget {
  final Color color;
  final IconData? icon;
  final String? label;
  const _Pill({required this.color, this.icon, this.label});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.of(context, Motion.panel),
      curve: Motion.ease,
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, color: color, size: 15), const SizedBox(width: 7)],
          Text(label ?? '', style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface,
          )),
        ],
      ),
    );
  }
}

class _GameModePill extends ConsumerWidget {
  const _GameModePill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = ref.watch(gameModeProvider);
    if (!game.isGamingActive) return const SizedBox.shrink();
    return _Pill(
      color: GlassConstants.neonViolet,
      icon: Icons.sports_esports_rounded,
      label: '${game.activeGameName} · ${game.formattedDuration}',
    );
  }
}

class _EcoModePill extends StatelessWidget {
  final bool isGreenMode;
  const _EcoModePill({required this.isGreenMode});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isGreenMode
          ? 'Green Mode is on (lower CPU and RAM polling)'
          : 'Standard mode. Click to set up Green Mode',
      child: InkWell(
        onTap: () => context.push(AppRoutes.greenMode),
        borderRadius: GlassConstants.pillRadius,
        child: _Pill(
          color: isGreenMode ? GlassConstants.neonGreen : GlassConstants.neonAmber,
          icon: isGreenMode ? Icons.eco_rounded : Icons.bolt_rounded,
          label: isGreenMode ? 'Eco mode' : 'Standard mode',
        ),
      ),
    );
  }
}

// ── Metrics row ───────────────────────────────────────────────
class _MetricsRow extends ConsumerWidget {
  final SystemMonitorState monitor;
  final AppPrefs? prefs;
  const _MetricsRow({required this.monitor, this.prefs});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modelInfo = prefs?.modelInfo;
    final slots = prefs?.maxPreloadApps ?? 5;
    final hit = ref.watch(liveHitRateProvider).value;

    // As many columns as fit, balanced across rows; tiles in a row share a height.
    return AutoGrid(
      minTileWidth: 190,
      children: [
        MetricTile(
          // Estimated from a per-preload constant; not a measured launch time.
          label: 'Time saved', icon: Icons.bolt_rounded,
          value: prefs?.timeSavedLabel ?? '0.0s', unit: '',
          subtitle: 'estimated · ${prefs?.preloadCount ?? 0} preloads',
        ),
        MetricTile(
          // Measured: apps you launched that ZARI had predicted / preloaded (backend-scored).
          label: 'Hit rate · 7d', icon: Icons.track_changes_rounded,
          value: hit?.label ?? '--', unit: '',
          subtitle: hit == null || hit.scored == 0
              ? 'no app launches scored yet'
              : '${hit.hits}/${hit.scored} launches were ready',
        ),
        MetricTile(
          // Held-out, newest data: next app among the user's own number of preloads (training_status.json).
          label: 'Accuracy', icon: Icons.psychology_rounded,
          value: modelInfo?.preloadAccuracyLabel(slots) ?? '--', unit: '',
          subtitle: [
            slots == 1 ? '1 app preloaded' : 'next app in your $slots preloads',
            if (modelInfo?.heldOutSummary(slots).isNotEmpty ?? false) modelInfo!.heldOutSummary(slots),
          ].join(' · '),
        ),
        MetricTile(
          label: 'Processes', icon: Icons.apps_rounded,
          value: monitor.processes.length.toString(), unit: '',
        ),
        MetricTile(
          label: 'Zombies', icon: Icons.bug_report_rounded,
          value: monitor.zombieProcesses.length.toString(), unit: '',
          valueColor: monitor.zombieProcesses.isNotEmpty
              ? GlassConstants.neonRed : GlassConstants.neonGreen,
          isHighlighted: monitor.zombieProcesses.isNotEmpty,
        ),
      ],
    );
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
    final isDark = theme.brightness == Brightness.dark;
    final target = pct > 85 ? GlassConstants.neonRed
        : pct > 65 ? GlassConstants.neonAmber
        : GlassConstants.neonViolet;

    // The colour eases across the 65 % / 85 % thresholds instead of snapping.
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: target),
      duration: Motion.of(context, Motion.chart),
      builder: (context, c, _) {
    final gaugeColor = c ?? target;
    return Container(
      padding: kCardPadding,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D0D0D) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: isDark ? const Color(0xFF222222) : GlassConstants.borderWeak),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Memory', style: theme.textTheme.labelMedium),
          const SizedBox(height: 14),
          Row(
            children: [
              CircularPercentIndicator(
                radius: 54,
                lineWidth: 10,
                percent: (pct / 100).clamp(0.0, 1.0),
                center: AnimatedNumber('${pct.toStringAsFixed(0)}%',
                    duration: Motion.chart,
                    style: theme.textTheme.headlineMedium?.copyWith(color: gaugeColor)),
                progressColor: gaugeColor,
                backgroundColor: gaugeColor.withValues(alpha: 0.12),
                circularStrokeCap: CircularStrokeCap.round,
                animation: !Motion.reduced(context),
                animateFromLastPercent: true,
                animationDuration: Motion.live.inMilliseconds,
                curve: Motion.ease,
              ),
              const SizedBox(width: 22),
              Expanded(
                child: ram == null
                    ? Text('Reading memory…', style: theme.textTheme.bodyMedium)
                    : Column(children: [
                        _RamBar(label: 'Used',      value: ram.usedGb,      total: ram.totalGb, color: gaugeColor),
                        const SizedBox(height: 10),
                        _RamBar(label: 'Available', value: ram.availableGb, total: ram.totalGb, color: GlassConstants.neonGreen),
                        const SizedBox(height: 10),
                        Row(children: [
                          Text('Total', style: theme.textTheme.bodyMedium),
                          const Spacer(),
                          Text('${ram.totalGb.toStringAsFixed(1)} GB',
                              style: GoogleFonts.dmMono(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
                        ]),
                      ]),
              ),
            ],
          ),
        ],
      ),
    );
      },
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
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: pct),
              duration: Motion.of(context, Motion.live),
              curve: Motion.ease,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v, minHeight: 7,
                backgroundColor: color.withValues(alpha: 0.08),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        AnimatedNumber('${value.toStringAsFixed(1)} GB',
            duration: Motion.chart,
            style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

// ── RAM usage chart: one sample per system poll, last 6 minutes ──
class _SparklineCard extends ConsumerWidget {
  const _SparklineCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(ramHistoryProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted;
    final mono = TextStyle(fontSize: 10, color: muted);

    if (history.length < 2) {
      return SizedBox(
        height: 140,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Skeleton(height: 90, radius: 12),
          const SizedBox(height: 8),
          Text('Collecting RAM samples… (one every 3 s)', style: mono),
        ]),
      );
    }

    final now = history.last.at;
    final values = history.map((h) => h.usagePercent).toList();
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final current = values.last;
    final change = current - values.first;
    final range = ramChartRange(values);
    const autoCleanAt = 75.0; // the action engine starts zombie clean-up at >= 75 %

    // x = seconds before now (negative), so the axis reads -6m … now.
    final spots = [
      for (final h in history) FlSpot(-now.difference(h.at).inMilliseconds / 1000.0, h.usagePercent),
    ];
    final usedGb = history.last.usedGb;
    final totalGb = history.last.totalGb;
    final memText = usedGb != null && totalGb != null
        ? '  ${usedGb.toStringAsFixed(1)}/${totalGb.toStringAsFixed(1)} GB'
        : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D0D0D) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: isDark ? const Color(0xFF222222) : GlassConstants.borderWeak),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.show_chart_rounded, size: 16, color: GlassConstants.neonCyan),
              const SizedBox(width: 8),
              Text('RAM usage · last ${RamHistoryNotifier.window.inMinutes} min', style: theme.textTheme.labelMedium),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: GlassConstants.neonCyan.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${current.toStringAsFixed(1)}%$memText',
                  style: const TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w700, color: GlassConstants.neonCyan),
                ),
              ),
              const Spacer(),
              Text(
                'MIN ${minVal.toStringAsFixed(1)}%  MAX ${maxVal.toStringAsFixed(1)}%  '
                '${change >= 0 ? '▲' : '▼'}${change.abs().toStringAsFixed(1)}',
                style: mono,
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 110,
            // Own layer: the chart's slide doesn't repaint the card, and other motion doesn't repaint the chart.
            child: RepaintBoundary(child: LineChart(
              LineChartData(
                minX: -RamHistoryNotifier.window.inSeconds.toDouble(),
                maxX: 0,
                minY: range.min,
                maxY: range.max,
                clipData: const FlClipData.all(),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  verticalInterval: 60,
                  horizontalInterval: (range.max - range.min) / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: isDark ? const Color(0xFF222222).withValues(alpha: 0.6) : GlassConstants.borderWeak,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                  getDrawingVerticalLine: (_) => FlLine(
                    color: isDark
                        ? const Color(0xFF222222).withValues(alpha: 0.35)
                        : GlassConstants.borderWeak.withValues(alpha: 0.5),
                    strokeWidth: 1,
                  ),
                ),
                extraLinesData: ExtraLinesData(horizontalLines: [
                  if (autoCleanAt > range.min && autoCleanAt < range.max)
                    HorizontalLine(
                      y: autoCleanAt,
                      color: GlassConstants.neonAmber.withValues(alpha: 0.7),
                      strokeWidth: 1,
                      dashArray: [6, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        style: mono.copyWith(color: GlassConstants.neonAmber),
                        labelResolver: (_) => 'auto-clean 75%',
                      ),
                    ),
                ]),
                titlesData: FlTitlesData(
                  show: true,
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 34,
                      interval: (range.max - range.min) / 2,
                      getTitlesWidget: (val, _) => Text('${val.toStringAsFixed(0)}%', style: mono),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 16,
                      interval: 60,
                      getTitlesWidget: (val, _) => Text(val == 0 ? 'now' : '${(val / 60).round()}m', style: mono),
                    ),
                  ),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (items) => [
                      for (final it in items)
                        LineTooltipItem(
                          '${it.y.toStringAsFixed(1)}%  (${(-it.x).round()} s ago)',
                          const TextStyle(fontSize: 10, color: Colors.white),
                        ),
                    ],
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    curveSmoothness: 0.2,
                    preventCurveOverShooting: true,
                    color: GlassConstants.neonViolet,
                    barWidth: 2.2,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      checkToShowDot: (spot, _) => spot.x == spots.last.x,
                      getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                        radius: 4,
                        color: GlassConstants.neonViolet,
                        strokeWidth: 2,
                        strokeColor: Colors.white,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          GlassConstants.neonViolet.withValues(alpha: 0.20),
                          GlassConstants.neonViolet.withValues(alpha: 0.0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
              // New samples slide in; the line morphs instead of redrawing.
              duration: Motion.of(context, Motion.live),
              curve: Motion.ease,
            )),
          ),
          const SizedBox(height: 4),
          Text(
            (maxVal - minVal) < 1.0
                ? 'RAM steady (within ${(maxVal - minVal).toStringAsFixed(1)} points) – a flat line here is real data.'
                : '${history.length} samples, one every ~3 s.',
            style: mono,
          ),
        ],
      ),
    );
  }
}

// ── Up next (hero) ────────────────────────────────────────────
/// The dashboard's lead card: the app ZARI expects next, shown with its real
/// icon, how sure the model is, the runners-up, and the live pipeline.
class _UpNextHero extends ConsumerWidget {
  const _UpNextHero();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final st = ref.watch(engineStatusProvider).value;
    final live = st != null && st.isLive;
    final fallback = ref.watch(predictionProvider).prediction;
    final app = live ? st.predictedApp : fallback?.predictedAppName;
    final p = live ? st.confidence ?? 0 : fallback?.confidenceScore ?? 0;
    bool isWarm(String a) =>
        live && st.preloads.any((x) => x.app == a && (x.state == 'warm' || x.state == 'warmed'));
    final warm = app != null && isWarm(app);
    final others = live ? st.top.where((t) => t.$1 != app).take(3).toList() : const <(String, double)>[];

    final (statusText, statusColor) = !live
        ? ('Engine stopped', GlassConstants.neonRed)
        : !st.safetyOk
            ? ('Paused for safety', GlassConstants.neonAmber)
            : warm
                ? ('Warm in RAM', GlassConstants.neonGreen)
                : ('Predicted', scheme.primary);

    return GlassCard(
      onTap: () => context.go(AppRoutes.inference),
      padding: EdgeInsets.zero,
      borderRadius: GlassConstants.largeRadius,
      child: Container(
        padding: kCardPadding,
        decoration: BoxDecoration(
          borderRadius: GlassConstants.largeRadius,
          gradient: RadialGradient(
            center: const Alignment(-1.1, -1.3),
            radius: 1.6,
            colors: [scheme.primary.withValues(alpha: isDark ? 0.16 : 0.10), scheme.primary.withValues(alpha: 0)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text('Up next', style: theme.textTheme.labelMedium),
              const Spacer(),
              _StatusDot(text: statusText, color: statusColor),
            ]),
            const SizedBox(height: 18),
            AnimatedSwitcher(
              duration: Motion.of(context, Motion.enter),
              switchInCurve: Motion.enterCurve,
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: Tween(begin: const Offset(0, 0.15), end: Offset.zero).animate(a), child: c),
              ),
              child: Row(
                key: ValueKey(app),
                children: [
                  if (app != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withValues(alpha: isDark ? 0.06 : 0.04),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: scheme.outline),
                      ),
                      child: AppIcon(app, size: 56),
                    )
                  else
                    const EmptyMark(Icons.hourglass_empty_rounded),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(app == null ? 'Learning your routine' : appTitle(app),
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.displayMedium?.copyWith(fontSize: 40)),
                        const SizedBox(height: 4),
                        Text(
                          app == null
                              ? 'No confident guess yet. ZARI predicts every few seconds.'
                              : live
                                  ? '${st.model ?? 'Forest'} model'
                                    '${st.verifierApp == null ? '' : st.verifierAgreed ? ', network agrees' : ', network says ${appTitle(st.verifierApp!)}'}'
                                  : 'In-app model (engine not running)',
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  if (app != null)
                    AnimatedNumber('${(p * 100).toStringAsFixed(0)}%',
                        duration: Motion.chart,
                        style: theme.textTheme.displayMedium?.copyWith(fontSize: 44, color: scheme.primary)),
                ],
              ),
            ),
            if (app != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: GlassConstants.pillRadius,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: p),
                  duration: Motion.of(context, Motion.chart),
                  curve: Motion.ease,
                  builder: (_, v, __) => LinearProgressIndicator(
                    value: v, minHeight: 8,
                    backgroundColor: scheme.onSurface.withValues(alpha: 0.08),
                  ),
                ),
              ),
            ],
            if (others.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Also likely', style: theme.textTheme.labelMedium),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final o in others)
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: GlassConstants.pillRadius,
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      AppIcon(o.$1, size: 22),
                      const SizedBox(width: 8),
                      Text(appTitle(o.$1), style: theme.textTheme.titleSmall),
                      const SizedBox(width: 8),
                      Text('${(o.$2 * 100).toStringAsFixed(0)}%',
                          style: GoogleFonts.dmMono(fontSize: 12, color: scheme.onSurfaceVariant)),
                      if (isWarm(o.$1)) ...[
                        const SizedBox(width: 6),
                        const Icon(Icons.bolt_rounded, size: 14, color: GlassConstants.neonGreen),
                      ],
                    ]),
                  ),
              ]),
            ],
            if (st != null) ...[
              const SizedBox(height: 22),
              // The pipeline: one pulse per engine update travels context → model → preload → ready.
              EnginePipelineFlow(
                tick: st.updatedAt,
                live: live,
                stages: [
                  PipelineStage(icon: Icons.sensors_rounded, label: 'Context',
                      detail: st.activeApp ?? 'no app in front', color: GlassConstants.neonCyan),
                  PipelineStage(icon: Icons.psychology_rounded,
                      label: st.model ?? 'Forest',
                      detail: st.predictedApp == null ? 'nothing to predict'
                          : '${appTitle(st.predictedApp!)} ${(100 * (st.confidence ?? 0)).toStringAsFixed(0)}%',
                      color: scheme.primary),
                  PipelineStage(icon: Icons.bolt_rounded, label: 'Preload',
                      detail: st.preloads.isEmpty ? 'nothing planned'
                          : '${st.preloads.where((x) => x.state == 'warm' || x.state == 'warmed').length}/${st.preloads.length} warm',
                      color: GlassConstants.neonAmber),
                  PipelineStage(
                      icon: st.safetyOk ? Icons.rocket_launch_rounded : Icons.shield_rounded,
                      label: 'Ready',
                      detail: !st.safetyOk ? 'paused for safety'
                          : st.preloads.any((x) => x.state == 'warm' || x.state == 'warmed') ? 'opens fast' : 'waiting',
                      color: st.safetyOk ? GlassConstants.neonGreen : GlassConstants.neonRed),
                ],
              ),
              if (st.blocked != null) ...[
                const SizedBox(height: 10),
                Text(st.blocked!, style: theme.textTheme.bodySmall?.copyWith(color: GlassConstants.neonAmber)),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusDot extends StatelessWidget {
  final String text;
  final Color color;
  const _StatusDot({required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: GlassConstants.pillRadius,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
        ]),
      );
}

/// "microsoft teams" -> "Microsoft Teams"; "vs code" -> "VS Code" (labels are stored lower case).
String appTitle(String app) => app
    .split(' ')
    .map((w) => w.isEmpty ? w : (w.length <= 2 ? w.toUpperCase() : w[0].toUpperCase() + w.substring(1)))
    .join(' ');

// ── Ready in RAM ──────────────────────────────────────────────
/// The apps the engine has warmed right now, each with its real icon.
class _WarmAppsCard extends ConsumerWidget {
  const _WarmAppsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final st = ref.watch(engineStatusProvider).value;
    final preloads = st != null && st.isLive ? st.preloads : const <EnginePreload>[];

    return GlassCard(
      padding: kCardPadding,
      borderRadius: GlassConstants.largeRadius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('Ready in RAM', style: theme.textTheme.labelMedium),
            const Spacer(),
            if (st != null)
              Text('${(st.warmedMbToday / 1024).toStringAsFixed(1)} GB warmed today',
                  style: theme.textTheme.bodySmall),
          ]),
          const SizedBox(height: 14),
          if (preloads.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                st == null || !st.isLive
                    ? 'Start the background engine to preload apps.'
                    : 'Nothing preloaded right now. Apps appear here once ZARI is confident.',
                style: theme.textTheme.bodyMedium,
              ),
            )
          else
            for (final x in preloads) ...[
              Row(children: [
                AppIcon(x.app, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(appTitle(x.app), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                    Text(
                      '${x.source == 'model' ? 'Predicted' : x.source == 'pinned' ? 'Pinned' : appTitle(x.source)}'
                      ' · ${(x.probability * 100).toStringAsFixed(0)}%',
                      style: theme.textTheme.bodySmall,
                    ),
                  ]),
                ),
                _StatusDot(
                  text: x.state == 'warm' || x.state == 'warmed' ? 'Warm'
                      : x.state == 'blocked' ? 'Blocked' : 'Warming',
                  color: x.state == 'warm' || x.state == 'warmed' ? GlassConstants.neonGreen
                      : x.state == 'blocked' ? GlassConstants.neonRed : GlassConstants.neonAmber,
                ),
              ]),
              if (x != preloads.last) Divider(height: 22, color: scheme.outline),
            ],
        ],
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
      final s = monitor.safetyState;
      final reason = switch (s.reason) {
        SafetyReason.temperature => 'Temp ${s.currentTemp?.toStringAsFixed(1)}°C – safety blocked',
        SafetyReason.ram => 'RAM ${s.currentRam?.toStringAsFixed(0)}% – predictions paused',
        _ => 'Battery ${s.currentBattery?.toStringAsFixed(0)}% – safety blocked',
      };
      items.add(_AI(Icons.shield_rounded, reason, 'now', GlassConstants.neonRed, id: 'safety-block'));
    } else {
      items.add(_AI(Icons.shield_rounded, 'Safety check passed – all systems nominal', 'live', GlassConstants.neonGreen, id: 'safety-ok'));
    }

    // ── RAM warning ──────────────────────────────────────────
    if (ram != null) {
      if (ram.usagePercent > 80) {
        items.add(_AI(
          Icons.memory_rounded,
          'HIGH RAM: ${ram.usedGb.toStringAsFixed(1)} GB used (${ram.usagePercent.toStringAsFixed(0)}%)',
          'live',
          GlassConstants.neonRed,
          id: 'ram-high',
        ));
      } else {
        items.add(_AI(
          Icons.memory_rounded,
          'RAM OK: ${ram.usedGb.toStringAsFixed(1)} / ${ram.totalGb.toStringAsFixed(0)} GB used',
          'live',
          GlassConstants.neonCyan,
          id: 'ram-ok',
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
          id: 'zombie:${z.pid}',
        ));
      }
      if (zombies.length > 2) {
        items.add(_AI(
          Icons.bug_report_rounded,
          '+${zombies.length - 2} more zombie processes',
          'live',
          GlassConstants.neonAmber,
          id: 'zombie-more',
        ));
      }
    } else {
      items.add(_AI(Icons.bug_report_rounded, 'No zombie processes detected', 'live', GlassConstants.neonGreen, id: 'zombie-none'));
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
        id: 'proc:${p.name}',
      ));
    }

    // ── Prediction blocked? ───────────────────────────────────
    if (monitor.isPredictionBlocked) {
      items.add(_AI(Icons.schedule_rounded, 'Inference blocked by schedule window', 'live', GlassConstants.neonAmber, id: 'schedule'));
    }

    return items;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor = ref.watch(systemMonitorProvider);
    final theme   = Theme.of(context);
    final isDark  = theme.brightness == Brightness.dark;
    final items   = _buildItems(monitor);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D0D0D) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: isDark ? const Color(0xFF222222) : GlassConstants.borderWeak),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isDark ? GlassConstants.neonViolet.withValues(alpha: 0.15) : GlassConstants.violetFill,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.timeline_rounded,
                  size: 14, color: GlassConstants.neonViolet),
            ),
            const SizedBox(width: 10),
            Text('Live activity', style: theme.textTheme.labelMedium),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isDark ? GlassConstants.neonGreen.withValues(alpha: 0.15) : GlassConstants.greenFill,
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
                      fontSize: 10,
                      color: GlassConstants.neonGreen, fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    )),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 14),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('Waiting for system data…',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted,
                  )),
              ),
            )
          else
            for (var i = 0; i < items.length; i++)
              Entrance(
                id: 'feed:${items[i].id}',
                index: i,
                child: _ActivityRow(
                  key: ValueKey(items[i].id),
                  item: items[i],
                  isLast: i == items.length - 1,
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
  /// Stable identity of the row (its text changes every poll); a new id slides in once.
  final String id;
  const _AI(this.icon, this.text, this.time, this.color, {required this.id});
}

class _ActivityRow extends StatelessWidget {
  final _AI  item;
  final bool isLast;
  const _ActivityRow({super.key, required this.item, required this.isLast});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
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
                    child: Container(width: 1, color: isDark ? const Color(0xFF222222) : GlassConstants.borderWeak),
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
                      color: isDark ? const Color(0xFFF2F2F2) : GlassConstants.textPrimary,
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
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted, letterSpacing: 0.5,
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