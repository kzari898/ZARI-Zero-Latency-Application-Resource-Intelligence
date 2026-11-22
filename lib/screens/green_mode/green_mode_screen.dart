// ============================================================
//  screens/green_mode/green_mode_screen.dart
//  Module 10 – Green Mode Manager
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/glass_constants.dart';
import '../../services/green_mode_service.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';
import '../../core/motion/motion.dart';

final _greenStatsProvider = FutureProvider<GreenStats>((ref) async {
  // Re-fetch when green mode toggles
  ref.watch(greenModeProvider);
  return ref.read(greenModeProvider.notifier).loadStats();
});

class GreenModeScreen extends ConsumerStatefulWidget {
  const GreenModeScreen({super.key});

  @override
  ConsumerState<GreenModeScreen> createState() => _GreenModeScreenState();
}

class _GreenModeScreenState extends ConsumerState<GreenModeScreen>
    with SingleTickerProviderStateMixin {
  /// The screen's moment: one ring blooms out of the leaf when Green Mode turns on.
  /// (It replaced an endless glow, which kept repainting on the energy-saving screen.)
  late final AnimationController _bloomCtrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void dispose() {
    _bloomCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isGreen = ref.watch(greenModeProvider);
    final monitor = ref.watch(systemMonitorProvider);
    ref.listen<bool>(greenModeProvider, (prev, next) {
      if (next && prev == false && !Motion.reduced(context)) _bloomCtrl.forward(from: 0);
    });
    final theme   = Theme.of(context);
    final isDark  = theme.brightness == Brightness.dark;

    final accent      = isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan;
    final fillColor   = isGreen
        ? (isDark ? const Color(0xFF132A24) : GlassConstants.greenFill)
        : (isDark ? const Color(0xFF12151A) : GlassConstants.cyanFill);
    final borderColor = isGreen ? GlassConstants.borderSuccess : GlassConstants.borderPrimary;

    return Entrance(
      id: 'green-mode',
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ─────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Removed Module Label
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          'GREEN MODE',
                          style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5),
                        ),
                        if (isGreen) ...[
                          const SizedBox(width: 16),
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: Motion.reduced(context) ? 1 : 0.8, end: 1),
                            duration: Motion.enter,
                            curve: Curves.easeOutBack,
                            builder: (_, v, child) => Transform.scale(scale: v, child: child),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF132A24) : GlassConstants.greenFill,
                                borderRadius: GlassConstants.pillRadius,
                                border: Border.all(color: GlassConstants.neonGreen.withValues(alpha: 0.7)),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.eco_rounded, size: 12, color: GlassConstants.neonGreen),
                                  SizedBox(width: 6),
                                  Text(
                                    'ENERGY SAVING ACTIVE',
                                    style: TextStyle(
                                      fontFamily: 'JetBrainsMono',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.5,
                                      color: GlassConstants.neonGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 32),

            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Left column ────────────────────────────
                  Expanded(
                    flex: 2,
                    child: Column(
                      children: [
                        // Main toggle card
                        _ToggleCard(
                          isGreen: isGreen,
                          accent: accent,
                          fillColor: fillColor,
                          borderColor: borderColor,
                          bloom: _bloomCtrl,
                          onToggle: () => ref.read(greenModeProvider.notifier).toggle(),
                        ),
                        const SizedBox(height: 16),
                        // Status card
                        _StatusCard(isGreen: isGreen, monitor: monitor),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),

                  // ── Right column ───────────────────────────
                  Expanded(
                    flex: 3,
                    child: SingleChildScrollView(
                      child: Column(
                        children: [
                          _InfoCard(),
                          const SizedBox(height: 16),
                          _MetricsCard(isGreen: isGreen, monitor: monitor),
                          const SizedBox(height: 16),
                          ref.watch(_greenStatsProvider).when(
                            loading: () => const SizedBox.shrink(),
                            error:   (_, __) => const SizedBox.shrink(),
                            data:    (stats) => _EcoGoalsCard(stats: stats),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Main toggle card ──────────────────────────────────────────
class _ToggleCard extends StatelessWidget {
  final bool isGreen;
  final Color accent;
  final Color fillColor;
  final Color borderColor;
  final AnimationController bloom;
  final VoidCallback onToggle;

  const _ToggleCard({
    required this.isGreen,
    required this.accent,
    required this.fillColor,
    required this.borderColor,
    required this.bloom,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: bloom,
      builder: (_, __) => GlassCard(
        backgroundColor: fillColor,
        borderColor: isGreen ? GlassConstants.neonGreen.withValues(alpha: 0.5) : borderColor,
        shadows: GlassConstants.cardShadow,
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            // Leaf icon, with the bloom ring growing out of it once when switched on
            SizedBox(
              width: 80, height: 80,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                if (bloom.isAnimating)
                  for (final delay in const [0.0, 0.25])
                    Builder(builder: (_) {
                      final t = ((bloom.value - delay) / (1 - delay)).clamp(0.0, 1.0);
                      final size = 80 + 90 * Motion.enterCurve.transform(t);
                      return IgnorePointer(
                        child: Container(
                          width: size, height: size,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: GlassConstants.neonGreen.withValues(alpha: 0.55 * (1 - t)), width: 2),
                          ),
                        ),
                      );
                    }),
            AnimatedContainer(
              duration: Motion.of(context, Motion.chart),
              width: 80, height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isGreen
                    ? GlassConstants.neonGreen.withValues(alpha: 0.15)
                    : (isDark ? const Color(0xFF12151A) : Colors.white),
                border: Border.all(color: accent.withValues(alpha: 0.4), width: 2),
              ),
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.slide),
                transitionBuilder: (c, a) => RotationTransition(
                  turns: Tween(begin: -0.1, end: 0.0).animate(a),
                  child: ScaleTransition(scale: a, child: c),
                ),
                child: Icon(
                  isGreen ? Icons.eco_rounded : Icons.eco_outlined,
                  key: ValueKey(isGreen),
                  size: 40,
                  color: accent,
                ),
              ),
            ),
              ]),
            ),
            const SizedBox(height: 20),

            AnimatedSwitcher(
              duration: Motion.of(context, Motion.slide),
              child: Text(
                isGreen ? 'GREEN MODE ON' : 'GREEN MODE OFF',
                key: ValueKey(isGreen),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 3,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isGreen
                  ? 'System is in energy-saving mode.\nPrediction runs every 15 seconds.'
                  : 'System running at full performance.\nPrediction runs every 3 seconds.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),

            // Toggle switch
            GestureDetector(
              onTap: onToggle,
              child: AnimatedContainer(
                duration: Motion.of(context, Motion.slide),
                width: 80, height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: isGreen
                      ? GlassConstants.neonGreen.withValues(alpha: 0.25)
                      : (isDark ? const Color(0xFF12151A) : GlassConstants.cardBackground),
                  border: Border.all(color: accent.withValues(alpha: 0.5), width: 1.5),
                ),
                child: Stack(
                  children: [
                    AnimatedPositioned(
                      duration: Motion.of(context, const Duration(milliseconds: 300)),
                      curve: Curves.easeOutBack,
                      left: isGreen ? 42 : 4,
                      top: 4,
                      child: Container(
                        width: 32, height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accent,
                          boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 8)],
                        ),
                        child: Icon(
                          isGreen ? Icons.eco_rounded : Icons.power_settings_new_rounded,
                          size: 16,
                          color: const Color(0xFF08090B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'TAP TO ${isGreen ? 'DISABLE' : 'ENABLE'}',
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Status card ───────────────────────────────────────────────
class _StatusCard extends StatelessWidget {
  final bool isGreen;
  final SystemMonitorState monitor;
  const _StatusCard({required this.isGreen, required this.monitor});

  @override
  Widget build(BuildContext context) {
    final theme    = Theme.of(context);
    final interval = isGreen ? '15 s' : '3 s';
    final accent   = isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CURRENT STATUS', style: theme.textTheme.labelSmall),
          const SizedBox(height: 16),
          _StatusRow(label: 'Poll Interval',   value: interval, color: accent),
          const SizedBox(height: 10),
          _StatusRow(label: 'Prediction',       value: monitor.isPredictionBlocked ? 'BLOCKED' : 'ACTIVE', color: monitor.isPredictionBlocked ? GlassConstants.neonAmber : GlassConstants.neonGreen),
          const SizedBox(height: 10),
          _StatusRow(label: 'RAM Processes',    value: monitor.processes.length.toString(), color: GlassConstants.neonViolet),
          const SizedBox(height: 10),
          _StatusRow(label: 'Safety',           value: monitor.safetyState.isBlocked ? 'BLOCKED' : 'CLEAR', color: monitor.safetyState.isBlocked ? GlassConstants.neonRed : GlassConstants.neonGreen),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final String label;
  final String value;
  final Color  color;
  const _StatusRow({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        Text(value, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12, color: color, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

// ── Info card ─────────────────────────────────────────────────
class _InfoCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('WHAT DOES GREEN MODE DO?', style: theme.textTheme.labelSmall),
          const SizedBox(height: 16),
          ..._bullets.map((b) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.check_circle_outline_rounded, size: 16, color: GlassConstants.neonGreen),
                const SizedBox(width: 12),
                Expanded(child: Text(b, style: theme.textTheme.bodyLarge)),
              ],
            ),
          )),
        ],
      ),
    );
  }

  static const _bullets = [
    'Reduces prediction polling from 3 s → 15 s, saving CPU cycles.',
    'Prevents aggressive application preloading.',
    'Limits background RAM scanning overhead.',
    'Slows background animation speed to reduce GPU usage.',
    'State is persisted locally — survives app restarts.',
  ];
}

// ── Metrics card ──────────────────────────────────────────────
class _MetricsCard extends StatelessWidget {
  final bool isGreen;
  final SystemMonitorState monitor;
  const _MetricsCard({required this.isGreen, required this.monitor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ram   = monitor.ramMetrics;

    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('SYSTEM METRICS', style: theme.textTheme.labelSmall),
          const SizedBox(height: 16),
          if (ram != null) ...[
            _MetricBar(label: 'RAM Usage', value: ram.usagePercent / 100, display: '${ram.usagePercent.toStringAsFixed(1)}%', color: ram.usagePercent > 80 ? GlassConstants.neonRed : GlassConstants.neonCyan),
            const SizedBox(height: 12),
            _MetricBar(label: 'RAM Used', value: ram.usedGb / ram.totalGb, display: '${ram.usedGb.toStringAsFixed(1)} GB', color: GlassConstants.neonViolet),
          ] else
            Center(child: Text('No RAM data yet.', style: theme.textTheme.bodyMedium)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isGreen
                  ? (isDark ? const Color(0xFF132A24) : GlassConstants.greenFill)
                  : (isDark ? const Color(0xFF142436) : GlassConstants.cyanFill),
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: isGreen ? (isDark ? GlassConstants.neonGreen.withValues(alpha: 0.4) : GlassConstants.borderSuccess) : (isDark ? GlassConstants.neonCyan.withValues(alpha: 0.4) : GlassConstants.borderPrimary)),
            ),
            child: Row(
              children: [
                Icon(isGreen ? Icons.savings_rounded : Icons.speed_rounded, size: 18, color: isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isGreen
                        ? 'Green Mode reduces prediction overhead by ~80%.'
                        : 'Normal mode runs full AI prediction every 3 seconds.',
                    style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricBar extends StatelessWidget {
  final String label;
  final double value;
  final String display;
  final Color  color;
  const _MetricBar({required this.label, required this.value, required this.display, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
            AnimatedNumber(display, duration: Motion.chart, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12, color: color)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: GlassConstants.pillRadius,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => LinearProgressIndicator(
              value: v, minHeight: 6,
              backgroundColor: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════
//  Eco Goals Card
// ═════════════════════════════════════════════════════════════
class _EcoGoalsCard extends StatelessWidget {
  final GreenStats stats;
  const _EcoGoalsCard({required this.stats});

  static const _dailyGoalMinutes = 60;

  static const _tips = [
    '💡 Green Mode reduces CPU overhead by ~80% — great for long study sessions.',
    '🌱 Even 30 minutes of Green Mode per day saves thousands of CPU cycles.',
    '🔋 Enable Green Mode when on battery to extend your laptop life.',
    '🌍 Lower CPU usage means less heat and a longer hardware lifespan.',
    '⚡ ZARI\'s Green Mode cuts background polling from 3s to 15s intervals.',
    '🌿 Consistent Green Mode usage can reduce fan noise significantly.',
  ];

  String get _todayTip {
    final idx = DateTime.now().day % _tips.length;
    return _tips[idx];
  }

  @override
  Widget build(BuildContext context) {
    final theme       = Theme.of(context);
    final isDark      = theme.brightness == Brightness.dark;
    final todayPct    = (stats.todayMinutes / _dailyGoalMinutes).clamp(0.0, 1.0);
    final totalH      = stats.totalMinutes ~/ 60;
    final totalMin    = stats.totalMinutes % 60;
    final badges      = stats.unlockedBadges;
    final allBadgeNames = ['🌱 Eco Starter', '⚡ Power Saver', '🌿 Green Advocate', '🌍 Green Champion'];

    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDark ? GlassConstants.neonGreen.withValues(alpha: 0.15) : GlassConstants.greenFill,
                borderRadius: GlassConstants.smallRadius,
              ),
              child: const Icon(Icons.emoji_events_rounded, size: 16, color: GlassConstants.neonGreen),
            ),
            const SizedBox(width: 10),
            Text('ECO GOALS & ACHIEVEMENTS', style: theme.textTheme.labelSmall),
          ]),
          const Divider(height: 24),

          // Daily goal
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('DAILY GOAL', style: theme.textTheme.bodyMedium),
            Text('${stats.todayMinutes} / $_dailyGoalMinutes min',
                style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12,
                    fontWeight: FontWeight.w700, color: GlassConstants.neonGreen)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: GlassConstants.pillRadius,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: todayPct),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v, minHeight: 10,
                backgroundColor: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
                valueColor: const AlwaysStoppedAnimation<Color>(GlassConstants.neonGreen),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            todayPct >= 1.0 ? '🎉 Daily goal reached!' : '${(todayPct * 100).round()}% of daily goal completed',
            style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9,
                color: todayPct >= 1.0 ? GlassConstants.neonGreen : (isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted)),
          ),
          const SizedBox(height: 20),

          // Lifetime stats row
          Row(children: [
            _EcoStat(label: 'Total Time', value: '${totalH}h ${totalMin}m', color: GlassConstants.neonCyan),
            const SizedBox(width: 12),
            _EcoStat(label: 'Today', value: '${stats.todayMinutes}m', color: GlassConstants.neonGreen),
            const SizedBox(width: 12),
            _EcoStat(label: 'Est. CO₂ Saved', value: '${(stats.totalMinutes * 0.02).toStringAsFixed(1)}g', color: GlassConstants.neonViolet),
          ]),
          const SizedBox(height: 20),

          // Achievement badges
          Text('ACHIEVEMENTS', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: allBadgeNames.map((name) {
            final unlocked = badges.any((b) => name.contains(b.name));
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: unlocked ? (isDark ? const Color(0xFF132A24) : GlassConstants.greenFill) : (isDark ? const Color(0xFF12151A) : GlassConstants.cardBackground),
                borderRadius: GlassConstants.pillRadius,
                border: Border.all(
                  color: unlocked ? GlassConstants.borderSuccess : (isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak),
                  width: unlocked ? 1.5 : 1,
                ),
                boxShadow: unlocked ? [BoxShadow(color: GlassConstants.neonGreen.withValues(alpha: 0.2), blurRadius: 8)] : [],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(name.split(' ').first, style: const TextStyle(fontSize: 14)),
                const SizedBox(width: 6),
                Text(
                  name.split(' ').skip(1).join(' '),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono', fontSize: 10, fontWeight: FontWeight.w700,
                    color: unlocked ? GlassConstants.neonGreen : const Color(0xFF8A929E),
                  ),
                ),
                if (!unlocked) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.lock_outline_rounded, size: 10, color: Color(0xFF8A929E)),
                ],
              ]),
            );
          }).toList()),
          const SizedBox(height: 20),

          // Eco tip
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF132A24) : GlassConstants.greenFill,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: isDark ? GlassConstants.neonGreen.withValues(alpha: 0.4) : GlassConstants.borderSuccess),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('💚', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ECO TIP OF THE DAY',
                    style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9,
                        fontWeight: FontWeight.w700, color: GlassConstants.neonGreen, letterSpacing: 1.5)),
                const SizedBox(height: 4),
                Text(_todayTip,
                    style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10,
                        color: GlassConstants.neonGreen, height: 1.5)),
              ])),
            ]),
          ),
        ],
      ),
    );
  }
}

class _EcoStat extends StatelessWidget {
  final String label, value; final Color color;
  const _EcoStat({required this.label, required this.value, required this.color});
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: GlassConstants.smallRadius,
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedNumber(value, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 16,
              fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9,
              color: color.withValues(alpha: 0.7))),
        ]),
      ),
    );
  }
}

