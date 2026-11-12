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
import '../../widgets/metric_tile.dart';
import '../../widgets/status_indicator.dart';
import '../../widgets/app_list_card.dart';
import '../../widgets/accuracy_chart_card.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;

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


    final prefs  = ref.watch(appPrefsProvider);
    final history = ref.watch(inferenceHistoryProvider);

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
              sliver: SliverToBoxAdapter(
                child: _MetricsRow(
                  monitor: monitor,
                  prefs: prefs.value,
                ),
              ),
            ),
            // ── Background engine status ─────────────────────
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(32, 20, 32, 0),
              sliver: SliverToBoxAdapter(child: _EnginePipelineCard()),
            ),
            // ── Gauge + prediction + activity ────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 0),
              sliver: SliverToBoxAdapter(
                child: SizedBox(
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
                ),
              ),
            ),
            // ── Pinned & Blacklisted apps ─────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 0),
              sliver: SliverToBoxAdapter(
                child: prefs.when(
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
                ),
              ),
            ),
            // ── Accuracy chart ────────────────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 32),
              sliver: SliverToBoxAdapter(
                child: history.when(
                  loading: () => const SizedBox(height: 80,
                    child: Center(child: CircularProgressIndicator(color: GlassConstants.neonViolet, strokeWidth: 2))),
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
              ),
            ),
          ],
        ),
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
        const _GameModePill(),
        const SizedBox(width: 12),
        _EcoModePill(isGreenMode: isGreenMode),
        const SizedBox(width: 12),
        _StatusPill(),
      ],
    );
  }
}

class _GameModePill extends ConsumerWidget {
  const _GameModePill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = ref.watch(gameModeProvider);
    if (!game.isGamingActive) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: GlassConstants.neonViolet.withValues(alpha: 0.15),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: GlassConstants.neonViolet, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: GlassConstants.neonViolet.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.sports_esports_rounded,
            color: GlassConstants.neonViolet,
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            '🎮 ${game.activeGameName.toUpperCase()} · ${game.formattedDuration}',
            style: const TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: GlassConstants.neonViolet,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _EcoModePill extends StatelessWidget {
  final bool isGreenMode;
  const _EcoModePill({required this.isGreenMode});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isGreenMode ? GlassConstants.neonGreen : GlassConstants.neonAmber;
    final bgColor = isGreenMode
        ? (isDark ? const Color(0xFF132A24) : GlassConstants.greenFill)
        : (isDark ? const Color(0xFF281F10) : GlassConstants.neonAmber.withValues(alpha: 0.10));
    final borderColor = isGreenMode
        ? GlassConstants.borderSuccess
        : (isDark ? GlassConstants.neonAmber.withValues(alpha: 0.5) : GlassConstants.neonAmber.withValues(alpha: 0.35));

    return InkWell(
      onTap: () => context.push(AppRoutes.greenMode),
      borderRadius: GlassConstants.pillRadius,
      child: Tooltip(
        message: isGreenMode
            ? 'Green Mode is Active (Lower CPU & RAM polling)'
            : 'Standard Mode (Click to configure Green Mode)',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: GlassConstants.pillRadius,
            border: Border.all(color: borderColor, width: 1.5),
            boxShadow: [
              if (isGreenMode)
                BoxShadow(
                  color: GlassConstants.neonGreen.withValues(alpha: 0.20),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isGreenMode ? Icons.eco_rounded : Icons.bolt_rounded,
                color: color,
                size: 16,
              ),
              const SizedBox(width: 8),
              Text(
                isGreenMode ? 'ECO ACTIVE' : 'STANDARD',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseFill = isDark ? const Color(0xFF132A24) : GlassConstants.greenFill;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: Color.lerp(baseFill,
              GlassConstants.neonGreen.withValues(alpha: isDark ? 0.25 : 0.18), _ctrl.value),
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
class _MetricsRow extends ConsumerWidget {
  final SystemMonitorState monitor;
  final AppPrefs? prefs;
  const _MetricsRow({required this.monitor, this.prefs});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ram = monitor.ramMetrics;
    final modelInfo = prefs?.modelInfo;
    final hit = ref.watch(liveHitRateProvider).value;

    return Row(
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
          valueColor: GlassConstants.neonGreen,
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          // Estimated from a per-preload constant; not a measured launch time.
          label: 'Time Saved (est.)', icon: Icons.bolt_rounded,
          value: prefs?.timeSavedLabel ?? '0.0s', unit: '',
          valueColor: GlassConstants.neonAmber,
          subtitle: '${prefs?.preloadCount ?? 0} preloads',
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          // Measured: predicted app opened within 10 min (backend-scored).
          label: 'Hit Rate (7d)', icon: Icons.track_changes_rounded,
          value: hit?.label ?? '--', unit: '',
          valueColor: GlassConstants.neonGreen,
          subtitle: hit == null || hit.scored == 0
              ? 'no scored predictions yet'
              : '${hit.hits}/${hit.scored} opened ≤10 min',
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          // Held-out accuracy on the most recent data, from training_status.json.
          label: 'Model Accuracy', icon: Icons.psychology_rounded,
          value: modelInfo?.accuracyLabel ?? '--', unit: '',
          valueColor: GlassConstants.neonCyan,
          subtitle: (modelInfo?.heldOutSummary.isNotEmpty ?? false)
              ? modelInfo!.heldOutSummary
              : '${modelInfo?.datasetLabel ?? "--"} samples',
        )),
        const SizedBox(width: 12),
        Expanded(child: MetricTile(
          label: 'Processes', icon: Icons.apps_rounded,
          value: monitor.processes.length.toString(), unit: '',
          valueColor: GlassConstants.neonViolet,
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
    final isDark = theme.brightness == Brightness.dark;
    final gaugeColor = pct > 85 ? GlassConstants.neonRed
        : pct > 65 ? GlassConstants.neonAmber
        : GlassConstants.neonViolet;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14162A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak, width: 1.5),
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
                  Text('${pct.toStringAsFixed(1)}%',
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
              animation: true, animationDuration: 800,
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

// ── Background engine: pipeline, RAM managed, hit rate (FR7.1, FR2.1) ──
class _EnginePipelineCard extends ConsumerWidget {
  const _EnginePipelineCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final st = ref.watch(engineStatusProvider).value;
    final muted = isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted;
    final mono = TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: isDark ? Colors.white70 : Colors.black87);

    Widget stat(String label, String value, Color color) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: theme.textTheme.labelSmall?.copyWith(color: muted)),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 16, fontWeight: FontWeight.w700, color: color)),
          ]),
        );

    final live = st != null && st.isLive;
    final hit = st?.hitRate;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14162A) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak, width: 1.5),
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
          if (st.preloads.isEmpty)
            Text('Preload: nothing planned', style: mono)
          else
            Wrap(spacing: 8, runSpacing: 6, children: [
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
            style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9, color: muted),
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
    final muted = isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted;
    final mono = TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9, color: muted);

    if (history.length < 2) {
      return Container(
        height: 140,
        alignment: Alignment.center,
        child: Text('Collecting RAM samples… (one every 3 s)', style: mono),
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
        color: isDark ? const Color(0xFF14162A) : Colors.white,
        borderRadius: GlassConstants.defaultRadius,
        border: Border.all(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak, width: 1.5),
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
            child: LineChart(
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
                    color: isDark ? const Color(0xFF2A2D4A).withValues(alpha: 0.6) : GlassConstants.borderWeak,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                  getDrawingVerticalLine: (_) => FlLine(
                    color: isDark
                        ? const Color(0xFF2A2D4A).withValues(alpha: 0.35)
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
                    gradient: const LinearGradient(colors: [GlassConstants.neonViolet, GlassConstants.neonCyan]),
                    barWidth: 2.2,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      checkToShowDot: (spot, _) => spot.x == spots.last.x,
                      getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                        radius: 4,
                        color: GlassConstants.neonCyan,
                        strokeWidth: 2,
                        strokeColor: Colors.white,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          GlassConstants.neonCyan.withValues(alpha: 0.25),
                          GlassConstants.neonViolet.withValues(alpha: 0.04),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
              ),
              duration: const Duration(milliseconds: 250),
            ),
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
    final isDark     = theme.brightness == Brightness.dark;
    final predState  = ref.watch(predictionProvider);
    final prediction = predState.prediction;
    final appName    = prediction?.predictedAppName ?? '---';
    final confidence = prediction?.confidenceScore  ?? 0.0;
    final shouldPreload = prediction?.shouldPreload  ?? false;
    final accentColor   = shouldPreload ? GlassConstants.neonGreen : GlassConstants.neonCyan;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: shouldPreload

                ? [isDark ? const Color(0xFF132A24) : const Color(0xFFDFF9F3), isDark ? const Color(0xFF14162A) : Colors.white]
                : [isDark ? const Color(0xFF1F1838) : GlassConstants.violetFill, isDark ? const Color(0xFF14162A) : Colors.white],
            begin: Alignment.topLeft, end: Alignment.bottomRight,
          ),
          borderRadius: GlassConstants.largeRadius,
          border: Border.all(
            color: shouldPreload
                ? (isDark ? GlassConstants.neonGreen.withValues(alpha: 0.5) : GlassConstants.borderSuccess)
                : (isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderPrimary),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseFill = isDark ? const Color(0xFF132A24) : GlassConstants.greenFill;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Color.lerp(baseFill,
              GlassConstants.neonGreen.withValues(alpha: isDark ? 0.35 : 0.28), _ctrl.value),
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
    final isDark  = theme.brightness == Brightness.dark;
    final items   = _buildItems(monitor);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14162A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak, width: 1.5),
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
                ? Center(
                    child: Text('Waiting for system data…',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 11,
                        color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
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
                    child: Container(width: 1.5, color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak),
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
                      color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary,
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
                          fontFamily: 'JetBrainsMono', fontSize: 9,
                          color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted, letterSpacing: 0.5,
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