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
import '../../widgets/status_indicator.dart';
import '../../widgets/app_list_card.dart';
import '../../widgets/accuracy_chart_card.dart';
import '../../widgets/engine_pipeline_flow.dart';
import '../../core/motion/motion.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  /// First open per session: sections arrive one after another (60 ms apart); revisits rest.
  static Widget _enter(int i, Widget child) => Entrance(id: 'dashboard', index: i, child: child);

  @override
  Widget build(BuildContext context) {
    final monitor = ref.watch(systemMonitorProvider);


    final prefs  = ref.watch(appPrefsProvider);
    final history = ref.watch(inferenceHistoryProvider);

    return ConnectivityGuard(
      child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 32, 32, 0),
              sliver: SliverToBoxAdapter(child: _enter(0, _Header())),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 0),
              sliver: SliverToBoxAdapter(
                child: _enter(1, _MetricsRow(
                  monitor: monitor,
                  prefs: prefs.value,
                )),
              ),
            ),
            // ── Background engine status ─────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 0),
              sliver: SliverToBoxAdapter(child: _enter(2, const _EnginePipelineCard())),
            ),
            // ── Gauge + prediction + activity ────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 0),
              sliver: SliverToBoxAdapter(
                child: _enter(3, SizedBox(
                  height: 600,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Column(children: [
                          Expanded(child: _RamGaugeCard(monitor: monitor)),
                          const SizedBox(height: 16),
                          const _SparklineCard(),
                        ]),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 4,
                        child: Column(children: [
                          _LiveInferenceBadge(
                              onTap: () => context.go(AppRoutes.inference)),
                          const SizedBox(height: 16),
                          const Expanded(child: _ActivityFeed()),
                        ]),
                      ),
                    ],
                  ),
                )),
              ),
            ),
            // ── Pinned & Blacklisted apps ─────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 0),
              sliver: SliverToBoxAdapter(
                child: _enter(4, prefs.when(
                  loading: () => const SizedBox.shrink(),
                  error:   (_, __) => const SizedBox.shrink(),
                  data: (p) => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: AppListCard(
                        title: 'PINNED APPS',
                        subtitle: 'Always pre-loaded into RAM',
                        icon: Icons.push_pin_rounded,
                        color: GlassConstants.neonGreen,
                        apps: p.pinnedApps,
                        excludedApps: p.blacklistedApps,
                        onAdd:    (a) => ref.read(appPrefsProvider.notifier).addPinned(a),
                        onRemove: (a) => ref.read(appPrefsProvider.notifier).removePinned(a),
                      )),
                      const SizedBox(width: 20),
                      Expanded(child: AppListCard(
                        title: 'BLOCKED APPS',
                        subtitle: 'Never pre-loaded (ignored by AI)',
                        icon: Icons.block_rounded,
                        color: GlassConstants.neonRed,
                        apps: p.blacklistedApps,
                        excludedApps: p.pinnedApps,
                        onAdd:    (a) => ref.read(appPrefsProvider.notifier).addBlacklisted(a),
                        onRemove: (a) => ref.read(appPrefsProvider.notifier).removeBlacklisted(a),
                      )),
                    ],
                  ),
                )),
              ),
            ),
            // ── Accuracy chart ────────────────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 32),
              sliver: SliverToBoxAdapter(
                child: _enter(5, history.when(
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
                )),
              ),
            ),
          ],
        ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────
class _Header extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isGreenMode = ref.watch(greenModeProvider);
    final now  = DateTime.now();
    final greeting = now.hour < 12 ? 'Good morning'
        : now.hour < 17 ? 'Good afternoon' : 'Good evening';
    final time = '${now.hour.toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$greeting · $time', style: theme.textTheme.bodyMedium),
            const SizedBox(height: 4),
            Text('Dashboard', style: theme.textTheme.headlineLarge),
            const SizedBox(height: 4),
            Text('Live memory, predictions and preloading on this PC',
                style: theme.textTheme.bodyMedium),
          ],
        ),
        const Spacer(),
        const _GameModePill(),
        const SizedBox(width: 10),
        _EcoModePill(isGreenMode: isGreenMode),
        const SizedBox(width: 10),
        const _EnginePill(),
      ],
    );
  }
}

/// One status-pill look for the header: tinted fill, thin border, no glow.
class _Pill extends StatelessWidget {
  final Color color;
  final IconData? icon;
  final String? label;
  final Widget? child;
  const _Pill({required this.color, this.icon, this.label, this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.of(context, Motion.panel),
      curve: Motion.ease,
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.10), Theme.of(context).colorScheme.surface),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: child ?? Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, color: color, size: 16), const SizedBox(width: 8)],
          Text(label ?? '', style: TextStyle(
            fontFamily: 'JetBrainsMono', fontSize: 11,
            fontWeight: FontWeight.w600, color: color, letterSpacing: 0.6,
          )),
        ],
      ),
    );
  }
}

/// The background engine's real state (it was a fixed "ZARI ACTIVE" label).
class _EnginePill extends ConsumerWidget {
  const _EnginePill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(engineStatusProvider).value;
    final (status, label, color) = st == null || !st.isLive
        ? (SystemStatus.blocked, 'ENGINE STOPPED', GlassConstants.neonRed)
        : !st.safetyOk
            ? (SystemStatus.warning, 'SAFETY PAUSE', GlassConstants.neonAmber)
            : (SystemStatus.running, 'ENGINE LIVE', GlassConstants.neonGreen);
    return Tooltip(
      message: st == null ? 'The background engine has not written a status yet'
          : !st.isLive ? 'No engine update for over a minute'
          : st.safetyReason ?? st.blocked ?? 'Predicting and preloading every ${st.pollSeconds.toStringAsFixed(0)} s',
      child: _Pill(color: color, child: StatusIndicator(status: status, label: label)),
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
          label: isGreenMode ? 'ECO ACTIVE' : 'STANDARD',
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
    final ram = monitor.ramMetrics;
    final modelInfo = prefs?.modelInfo;
    final slots = prefs?.maxPreloadApps ?? 3;
    final hit = ref.watch(liveHitRateProvider).value;

    // IntrinsicHeight + stretch: every tile matches the tallest one.
    return IntrinsicHeight(child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: MetricTile(
          label: 'RAM Used', icon: Icons.memory_rounded,
          value: ram != null ? ram.usedGb.toStringAsFixed(1) : '--', unit: 'GB',
          valueColor: _ramColor(ram?.usagePercent ?? 0),
          isHighlighted: (ram?.usagePercent ?? 0) > 80,
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          label: 'RAM Free', icon: Icons.check_circle_outline_rounded,
          value: ram != null ? ram.freeGb.toStringAsFixed(1) : '--', unit: 'GB',
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          // Estimated from a per-preload constant; not a measured launch time.
          label: 'Time Saved (est.)', icon: Icons.bolt_rounded,
          value: prefs?.timeSavedLabel ?? '0.0s', unit: '',
          subtitle: '${prefs?.preloadCount ?? 0} preloads',
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          // Measured: apps you launched that ZARI had predicted / preloaded (backend-scored).
          label: 'Hit Rate (7d)', icon: Icons.track_changes_rounded,
          value: hit?.label ?? '--', unit: '',
          subtitle: hit == null || hit.scored == 0
              ? 'no app launches scored yet'
              : '${hit.hits}/${hit.scored} launches were ready',
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          // Held-out, newest data: next app among the user's own number of preloads (training_status.json).
          label: 'Preload Accuracy', icon: Icons.psychology_rounded,
          value: modelInfo?.preloadAccuracyLabel(slots) ?? '--', unit: '',
          subtitle: [
            slots == 1 ? '1 app preloaded' : 'next app in your $slots preloads',
            if (modelInfo?.heldOutSummary(slots).isNotEmpty ?? false) modelInfo!.heldOutSummary(slots),
          ].join(' · '),
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          label: 'Processes', icon: Icons.apps_rounded,
          value: monitor.processes.length.toString(), unit: '',
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          label: 'Zombies', icon: Icons.bug_report_rounded,
          value: monitor.zombieProcesses.length.toString(), unit: '',
          valueColor: monitor.zombieProcesses.isNotEmpty
              ? GlassConstants.neonRed : GlassConstants.neonGreen,
          isHighlighted: monitor.zombieProcesses.isNotEmpty,
        )),
      ],
    ));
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
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: gaugeColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(Icons.memory_rounded, color: gaugeColor, size: 16),
              ),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('RAM UTILISATION', style: theme.textTheme.labelSmall),
                Text('Live monitor', style: theme.textTheme.bodyMedium?.copyWith(fontSize: 10)),
              ]),
            ],
          ),
          const SizedBox(height: 14),
          Center(
            child: CircularPercentIndicator(
              radius: 78,
              lineWidth: 12,
              percent: (pct / 100).clamp(0.0, 1.0),
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedNumber('${pct.toStringAsFixed(1)}%',
                      duration: Motion.chart,
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 23,
                        fontWeight: FontWeight.w800, color: gaugeColor,
                      )),
                  Text('IN USE', style: theme.textTheme.labelSmall?.copyWith(fontSize: 9)),
                ],
              ),
              progressColor: gaugeColor,
              backgroundColor: gaugeColor.withValues(alpha: 0.10),
              circularStrokeCap: CircularStrokeCap.round,
              animation: !Motion.reduced(context),
              animateFromLastPercent: true,
              animationDuration: Motion.live.inMilliseconds,
              curve: Motion.ease,
            ),
          ),
          const SizedBox(height: 14),
          if (ram != null) ...[
            _RamBar(label: 'Used',      value: ram.usedGb,      total: ram.totalGb, color: gaugeColor),
            const SizedBox(height: 6),
            _RamBar(label: 'Available', value: ram.availableGb, total: ram.totalGb, color: GlassConstants.neonGreen),
            const SizedBox(height: 6),
            _RamBar(label: 'Total',     value: ram.totalGb,     total: ram.totalGb, color: GlassConstants.neonCyan),
          ],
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
            style: TextStyle(fontFamily: 'JetBrainsMono',
                fontSize: 11, color: color, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

// ── Background engine: pipeline, RAM managed, hit rate (FR7.1, FR2.1) ──
class _EnginePipelineCard extends ConsumerWidget {
  const _EnginePipelineCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final st = ref.watch(engineStatusProvider).value;
    final muted = isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted;
    final mono = TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: isDark ? Colors.white70 : Colors.black87);

    Widget stat(String label, String value, Color color) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: theme.textTheme.labelSmall?.copyWith(color: muted)),
            const SizedBox(height: 4),
            AnimatedNumber(value, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 16, fontWeight: FontWeight.w700, color: color)),
          ]),
        );

    final live = st != null && st.isLive;
    final hit = st?.hitRate;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.memory_rounded, size: 16, color: live ? GlassConstants.neonGreen : GlassConstants.neonRed),
          const SizedBox(width: 8),
          Text('BACKGROUND ENGINE', style: theme.textTheme.labelSmall),
          const SizedBox(width: 8),
          Text(
            !live
                ? (st == null ? 'not running' : 'stopped – last update ${st.updatedAt}')
                : 'live • every ${st.pollSeconds.toStringAsFixed(0)} s${st.greenMode ? ' (Green Mode)' : ''}'
                    '${st.engineCpuPercent != null ? ' • ${st.engineCpuPercent!.toStringAsFixed(2)}% CPU' : ''}',
            style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: live ? GlassConstants.neonGreen : GlassConstants.neonRed),
          ),
        ]),
        if (st != null) ...[
          const SizedBox(height: 14),
          EnginePipelineFlow(
            tick: st.updatedAt,
            live: live,
            stages: [
              PipelineStage(icon: Icons.sensors_rounded, label: 'Context',
                  detail: st.activeApp ?? 'no app in front', color: GlassConstants.neonCyan),
              PipelineStage(icon: Icons.psychology_rounded,
                  label: '${st.model ?? 'Forest'}${st.verifierApp == null ? '' : ' + verifier'}',
                  detail: st.predictedApp == null
                      ? 'nothing to predict'
                      : '${st.predictedApp} ${(100 * (st.confidence ?? 0)).toStringAsFixed(0)}%'
                        '${st.verifierApp == null ? '' : st.verifierAgreed ? ' ✓' : ' ≠'}',
                  color: GlassConstants.neonViolet),
              PipelineStage(icon: Icons.bolt_rounded, label: 'Preload',
                  detail: st.preloads.isEmpty
                      ? 'nothing planned'
                      : '${st.preloads.where((p) => p.state == 'warm' || p.state == 'warmed').length}/${st.preloads.length} warm',
                  color: GlassConstants.neonAmber),
              PipelineStage(
                  icon: st.safetyOk ? Icons.rocket_launch_rounded : Icons.shield_rounded,
                  label: 'Ready',
                  detail: !st.safetyOk ? 'paused for safety'
                      : st.preloads.any((p) => p.state == 'warm' || p.state == 'warmed') ? 'opens fast' : 'waiting',
                  color: st.safetyOk ? GlassConstants.neonGreen : GlassConstants.neonRed),
            ],
          ),
          const SizedBox(height: 14),
          Row(children: [
            stat('HIT RATE (7 DAYS)', hit == null ? 'measuring…' : '${(hit * 100).toStringAsFixed(1)}%',
                GlassConstants.neonCyan),
            stat('SCORED', '${st.hits} / ${st.hits + st.misses}', GlassConstants.neonViolet),
            stat('RAM MANAGED TODAY', '${st.ramManagedMb.toStringAsFixed(0)} MB', GlassConstants.neonGreen),
            stat('CPU TEMP', st.cpuTempC == null ? 'n/a' : '${st.cpuTempC!.toStringAsFixed(0)} °C / ${st.tempThresholdC.toStringAsFixed(0)}',
                st.safetyOk ? GlassConstants.neonAmber : GlassConstants.neonRed),
          ]),
          const SizedBox(height: 14),
          // Pipeline: prediction → preload → launch
          Text(
            st.predictedApp == null
                ? 'Prediction: –'
                : 'Prediction: ${st.predictedApp} ${(100 * (st.confidence ?? 0)).toStringAsFixed(0)}% '
                    '(${st.model?.toLowerCase() ?? 'model'}'
                    '${st.verifierApp == null ? '' : st.verifierAgreed ? ', network agrees' : ', network says ${st.verifierApp}'})',
            style: mono,
          ),
          const SizedBox(height: 6),
          AnimatedSize(
            duration: Motion.of(context, Motion.panel),
            curve: Motion.ease,
            alignment: Alignment.topLeft,
            child: st.preloads.isEmpty
            ? Text('Preload: nothing planned', style: mono)
            : Wrap(spacing: 8, runSpacing: 6, children: [
              for (final p in st.preloads)
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    p.state == 'warmed' || p.state == 'warm' ? Icons.check_circle_rounded
                        : p.state == 'blocked' ? Icons.block_rounded : Icons.hourglass_top_rounded,
                    size: 14,
                    color: p.state == 'warmed' || p.state == 'warm' ? GlassConstants.neonGreen
                        : p.state == 'blocked' ? GlassConstants.neonRed : GlassConstants.neonAmber,
                  ),
                  label: Text('${p.app} • ${p.source} • ${p.state}', style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10)),
                ),
            ]),
          ),
          if (st.blocked != null) ...[
            const SizedBox(height: 6),
            Text('⚠ ${st.blocked}', style: mono.copyWith(color: GlassConstants.neonAmber)),
          ],
          const SizedBox(height: 6),
          Text(
            'Model: ${st.primaryModel} primary'
            '${st.locationStatus != null ? ' • location ${st.locationStatus}' : ''}'
            '${st.audioDevice != null ? ' • audio ${st.audioDevice}${st.headphones ? ' (headphones)' : ''}' : ''}'
            '${st.game != null ? ' • game ${st.game}' : ''}'
            '${st.unavailableApps.isNotEmpty ? ' • not installed: ${st.unavailableApps.join(', ')}' : ''}',
            style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: muted),
          ),
        ],
      ]),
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
    final muted = isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted;
    final mono = TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: muted);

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
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.show_chart_rounded, size: 16, color: GlassConstants.neonCyan),
              const SizedBox(width: 8),
              Text('RAM USAGE – LAST ${RamHistoryNotifier.window.inMinutes} MIN', style: theme.textTheme.labelSmall),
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
                      fontFamily: 'JetBrainsMono', fontSize: 10, fontWeight: FontWeight.w700, color: GlassConstants.neonCyan),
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
                    color: isDark ? const Color(0xFF262B33).withValues(alpha: 0.6) : GlassConstants.borderWeak,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                  getDrawingVerticalLine: (_) => FlLine(
                    color: isDark
                        ? const Color(0xFF262B33).withValues(alpha: 0.35)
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
                          const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: Colors.white),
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

// ── Live Inference badge card (from predictionProvider) ──────
class _LiveInferenceBadge extends ConsumerWidget {
  final VoidCallback onTap;
  const _LiveInferenceBadge({required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme      = Theme.of(context);
    final predState  = ref.watch(predictionProvider);
    final prediction = predState.prediction;
    final appName    = prediction?.predictedAppName ?? '---';
    final confidence = prediction?.confidenceScore  ?? 0.0;
    final shouldPreload = prediction?.shouldPreload  ?? false;
    final accentColor   = shouldPreload ? GlassConstants.neonGreen : GlassConstants.neonViolet;

    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(22),
      borderRadius: GlassConstants.largeRadius,
      borderColor: shouldPreload ? accentColor.withValues(alpha: 0.5) : null,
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
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: GlassConstants.smallRadius,
                  ),
                  child: Icon(Icons.psychology_rounded, color: accentColor, size: 18),
                ),
                const SizedBox(width: 10),
                Text('ML PREDICTION', style: theme.textTheme.labelSmall),
              ]),
              AnimatedSwitcher(
                duration: Motion.of(context, Motion.slide),
                switchInCurve: Motion.enterCurve,
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                child: shouldPreload ? const _PreloadBadge() : const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // A new prediction rolls in from below; the old one rises out.
          ClipRect(
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.enter),
              switchInCurve: Motion.enterCurve,
              switchOutCurve: Motion.ease,
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(a),
                  child: c,
                ),
              ),
              layoutBuilder: (cur, prev) =>
                  Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
              child: Text(appName, key: ValueKey(appName), style: theme.textTheme.headlineMedium),
            ),
          ),
          const SizedBox(height: 4),
          Text('Predicted next application to launch',
              style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Row(children: [
            AnimatedNumber('${(confidence * 100).toStringAsFixed(1)}%',
                duration: Motion.chart,
                style: TextStyle(fontFamily: 'JetBrainsMono',
                    fontSize: 14, fontWeight: FontWeight.w700, color: accentColor)),
            const SizedBox(width: 8),
            Expanded(child: ClipRRect(
              borderRadius: GlassConstants.pillRadius,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: confidence),
                duration: Motion.of(context, Motion.chart),
                curve: Motion.enterCurve,
                builder: (_, v, __) => LinearProgressIndicator(
                  value: v, minHeight: 6,
                  backgroundColor: accentColor.withValues(alpha: 0.12),
                  valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                ),
              ),
            )),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Text('Open full inference',
                style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
            const SizedBox(width: 4),
            Icon(Icons.arrow_forward_rounded, size: 14, color: theme.colorScheme.primary),
          ]),
        ],
      ),
    );
  }
}

class _PreloadBadge extends StatelessWidget {
  const _PreloadBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: GlassConstants.neonGreen.withValues(alpha: 0.14),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: GlassConstants.neonGreen.withValues(alpha: 0.5)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt_rounded, size: 12, color: GlassConstants.neonGreen),
          SizedBox(width: 4),
          Text('PRE-LOAD', style: TextStyle(fontFamily: 'JetBrainsMono',
              fontSize: 10, fontWeight: FontWeight.w700,
              letterSpacing: 0.8, color: GlassConstants.neonGreen)),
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
      final reason = monitor.safetyState.reason == SafetyReason.temperature
          ? 'Temp ${monitor.safetyState.currentTemp?.toStringAsFixed(1)}°C – safety blocked'
          : 'Battery ${monitor.safetyState.currentBattery?.toStringAsFixed(0)}% – safety blocked';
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
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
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
            Text('LIVE ACTIVITY', style: theme.textTheme.labelSmall),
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
                      fontFamily: 'JetBrainsMono', fontSize: 10,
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
                ? Center(
                    child: Text('Waiting for system data…',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 11,
                        color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted,
                      )),
                  )
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, i) => Entrance(
                      id: 'feed:${items[i].id}',
                      index: i,
                      child: _ActivityRow(
                        key: ValueKey(items[i].id),
                        item: items[i],
                        isLast: i == items.length - 1,
                      ),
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
                    child: Container(width: 1, color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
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
                      color: isDark ? const Color(0xFFE6E8EB) : GlassConstants.textPrimary,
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
                          fontFamily: 'JetBrainsMono', fontSize: 10,
                          color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted, letterSpacing: 0.5,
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