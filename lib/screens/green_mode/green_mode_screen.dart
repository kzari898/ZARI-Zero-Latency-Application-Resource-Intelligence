// ============================================================
//  screens/green_mode/green_mode_screen.dart
//  Module 10 – Green Mode Manager  (v3: two speeds)
//  A hero with the switch and a 60-second tape that shows how
//  often the engine checks in each mode, a side-by-side of what
//  changes, and the time spent green on a ring and a milestone track.
// ============================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/motion/motion.dart';
import '../../services/green_mode_service.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';

// Same values as the engine (GreenModeManager.GetPollInterval).
const _standardSeconds = 3;

/// Green interval chosen in Settings (15 s default). Set from the screen's build,
/// which rebuilds every card below it, so they all show the chosen value.
int _greenSeconds = GreenIntervalNotifier.defaultSeconds;

/// Checks the engine skips per green minute: 20 a minute become 4 at 15 s.
int get _skippedPerMinute => (60 / _standardSeconds - 60 / _greenSeconds).round();

String _every(int s) => GreenIntervalNotifier.label(s);

TextStyle _mono(double size, Color color, [FontWeight w = FontWeight.w500]) =>
    GoogleFonts.dmMono(fontSize: size, fontWeight: w, color: color);

String _hm(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  return h == 0 ? '${m}m' : '${h}h ${m}m';
}

/// 2160 -> "2,160".
String _fmtCount(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');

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
  /// The screen's moment: one ring blooms out of the switch when Green Mode turns on.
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
    _greenSeconds = ref.watch(greenIntervalProvider);
    final monitor = ref.watch(systemMonitorProvider);
    ref.listen<bool>(greenModeProvider, (prev, next) {
      if (next && prev == false && !Motion.reduced(context)) _bloomCtrl.forward(from: 0);
    });

    return PageScaffold(
      id: 'green-mode',
      header: PageHeader(
        eyebrow: 'Intelligence',
        title: 'Green mode',
        subtitle: isGreen
            ? 'Saving energy: ZARI checks less often and stops warming apps.'
            : 'Trade a little prediction speed for lower CPU, RAM and battery use.',
      ),
      sections: [
        _Hero(
          isGreen: isGreen,
          bloom: _bloomCtrl,
          onToggle: () => ref.read(greenModeProvider.notifier).toggle(),
        ),
        SplitRow(
          flex: const [6, 5],
          breakpoint: 980,
          children: [
            _CompareCard(isGreen: isGreen, monitor: monitor),
            ref.watch(_greenStatsProvider).when(
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
              data: (stats) => _ProgressCard(stats: stats, isGreen: isGreen),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Hero: switch + 60-second tape ─────────────────────────────
class _Hero extends StatelessWidget {
  final bool isGreen;
  final AnimationController bloom;
  final VoidCallback onToggle;
  const _Hero({required this.isGreen, required this.bloom, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan;

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(isGreen ? 'ENERGY SAVING' : 'FULL SPEED',
            style: _mono(11, accent).copyWith(letterSpacing: 2.4)),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.slide),
          child: Text(
            isGreen ? 'Green mode is on' : 'Green mode is off',
            key: ValueKey(isGreen),
            style: theme.textTheme.displaySmall?.copyWith(fontSize: 34, height: 1.1, letterSpacing: -0.8),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          isGreen
              ? 'The engine checks your context every ${_every(_greenSeconds)} and keeps no apps warm.'
              : 'The engine checks your context every $_standardSeconds seconds and warms the apps you are likely to open next.',
          style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5),
        ),
        const SizedBox(height: 24),
        _BigSwitch(isGreen: isGreen, bloom: bloom, onToggle: onToggle),
      ],
    );

    final tape = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('One minute of checks', style: theme.textTheme.labelMedium),
        const SizedBox(height: 16),
        _TapeLane(label: 'Standard', seconds: _standardSeconds, color: GlassConstants.neonCyan, active: !isGreen),
        const SizedBox(height: 16),
        _TapeLane(label: 'Green', seconds: _greenSeconds, color: GlassConstants.neonGreen, active: isGreen),
        const SizedBox(height: 10),
        Row(children: [
          const SizedBox(width: 84),
          Text('0 s', style: _mono(10.5, theme.colorScheme.onSurfaceVariant)),
          const Spacer(),
          Text('60 s', style: _mono(10.5, theme.colorScheme.onSurfaceVariant)),
        ]),
      ],
    );

    return AnimatedContainer(
      duration: Motion.of(context, Motion.chart),
      padding: kCardPadding,
      decoration: BoxDecoration(
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: accent.withValues(alpha: isDark ? 0.35 : 0.30)),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: isDark ? 0.14 : 0.09),
            isDark ? GlassConstants.darkCard : GlassConstants.cardBackground,
          ],
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 820) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [words, const SizedBox(height: 28), tape]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(flex: 5, child: words),
          const SizedBox(width: 40),
          Expanded(flex: 6, child: tape),
        ]);
      }),
    );
  }
}

/// One mode's checks across 60 seconds: a dot per engine tick.
class _TapeLane extends StatelessWidget {
  final String label;
  final int seconds;
  final Color color;
  final bool active;
  const _TapeLane({required this.label, required this.seconds, required this.color, required this.active});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final perMinute = 60 ~/ seconds;
    final c = active ? color : scheme.onSurfaceVariant.withValues(alpha: 0.6);
    return Row(children: [
      SizedBox(
        width: 84,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: active ? scheme.onSurface : scheme.onSurfaceVariant)),
          Text('every ${_every(seconds)}', style: _mono(10.5, c)),
        ]),
      ),
      Expanded(
        child: AnimatedOpacity(
          duration: Motion.of(context, Motion.panel),
          opacity: active ? 1 : 0.55,
          child: SizedBox(
            height: 28,
            child: CustomPaint(painter: _TapePainter(count: perMinute, color: c, track: scheme.onSurface.withValues(alpha: 0.08))),
          ),
        ),
      ),
      const SizedBox(width: 14),
      SizedBox(
        width: 44,
        child: Text(perMinute == 0 ? '<1×' : '$perMinute×', textAlign: TextAlign.right, style: _mono(16, c)),
      ),
    ]);
  }
}

class _TapePainter extends CustomPainter {
  final int count;
  final Color color, track;
  _TapePainter({required this.count, required this.color, required this.track});

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final line = Paint()..color = track..strokeWidth = 2..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, mid), Offset(size.width, mid), line);
    // Second ticks every 5 s.
    final tick = Paint()..color = track..strokeWidth = 1;
    for (var s = 0; s <= 60; s += 5) {
      final x = size.width * s / 60;
      canvas.drawLine(Offset(x, mid - 5), Offset(x, mid + 5), tick);
    }
    final dot = Paint()..color = color;
    final glow = Paint()..color = color.withValues(alpha: 0.25);
    final r = math.min(5.0, size.width / count / 3);
    for (var i = 0; i < count; i++) {
      final x = size.width * (i + 0.5) / count;
      canvas.drawCircle(Offset(x, mid), r + 3, glow);
      canvas.drawCircle(Offset(x, mid), r, dot);
    }
  }

  @override
  bool shouldRepaint(_TapePainter old) => old.count != count || old.color != color || old.track != track;
}

class _BigSwitch extends StatelessWidget {
  final bool isGreen;
  final AnimationController bloom;
  final VoidCallback onToggle;
  const _BigSwitch({required this.isGreen, required this.bloom, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan;
    const w = 168.0, h = 56.0, knob = 46.0;

    return Semantics(
      toggled: isGreen,
      button: true,
      label: 'Green mode',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onToggle,
          child: AnimatedBuilder(
            animation: bloom,
            builder: (context, _) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              // Bloom: two rings grow out of the switch once when it turns on.
              if (bloom.isAnimating)
                for (final delay in const [0.0, 0.25])
                  Builder(builder: (_) {
                    final t = ((bloom.value - delay) / (1 - delay)).clamp(0.0, 1.0);
                    final grow = 40 * Motion.enterCurve.transform(t);
                    return IgnorePointer(
                      child: Container(
                        width: w + grow, height: h + grow,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular((h + grow) / 2),
                          border: Border.all(color: GlassConstants.neonGreen.withValues(alpha: 0.55 * (1 - t)), width: 2),
                        ),
                      ),
                    );
                  }),
              AnimatedContainer(
                duration: Motion.of(context, Motion.slide),
                width: w, height: h,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(h / 2),
                  color: isGreen ? GlassConstants.neonGreen.withValues(alpha: 0.20) : scheme.onSurface.withValues(alpha: 0.05),
                  border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.5),
                ),
                child: Stack(children: [
                  AnimatedAlign(
                    duration: Motion.of(context, const Duration(milliseconds: 300)),
                    curve: Curves.easeOutBack,
                    alignment: isGreen ? Alignment.centerLeft : Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(isGreen ? 'ON' : 'OFF', style: _mono(13, isGreen ? GlassConstants.neonGreen : scheme.onSurfaceVariant)),
                    ),
                  ),
                  AnimatedAlign(
                    duration: Motion.of(context, const Duration(milliseconds: 300)),
                    curve: Curves.easeOutBack,
                    alignment: isGreen ? Alignment.centerRight : Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Container(
                        width: knob, height: knob,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: accent,
                          boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.5), blurRadius: 10)],
                        ),
                        child: AnimatedSwitcher(
                          duration: Motion.of(context, Motion.slide),
                          transitionBuilder: (c, a) => RotationTransition(
                            turns: Tween(begin: -0.1, end: 0.0).animate(a),
                            child: ScaleTransition(scale: a, child: c),
                          ),
                          child: Icon(
                            isGreen ? Icons.eco_rounded : Icons.bolt_rounded,
                            key: ValueKey(isGreen),
                            size: 22,
                            color: const Color(0xFF08090B),
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ── What changes: standard vs green ───────────────────────────
class _CompareCard extends StatelessWidget {
  final bool isGreen;
  final SystemMonitorState monitor;
  const _CompareCard({required this.isGreen, required this.monitor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    // (what, standard, green)
    final rows = [
      ('Context check', 'every $_standardSeconds s', 'every ${_every(_greenSeconds)}'),
      ('Checks per hour', _fmtCount(3600 ~/ _standardSeconds), _fmtCount(3600 ~/ _greenSeconds)),
      ('App preloading', 'on', 'paused'),
      ('Predictions on screen', 'live', 'slower to update'),
      ('Safety checks', 'running', 'running'),
    ];

    Widget cell(String text, {required bool lit, required Color color, bool head = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(color: lit ? color.withValues(alpha: 0.08) : null),
          child: Text(
            text,
            style: head
                ? _mono(11, lit ? color : scheme.onSurfaceVariant).copyWith(letterSpacing: 1.4)
                : _mono(13, lit ? color : scheme.onSurfaceVariant),
          ),
        );

    final predictionBlocked = monitor.isPredictionBlocked;
    final safetyBlocked = monitor.safetyState.isBlocked;

    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('What changes', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('The same switch drives this app and the background engine.', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 20),
        ClipRRect(
          borderRadius: GlassConstants.smallRadius,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
              borderRadius: GlassConstants.smallRadius,
            ),
            child: Table(
              columnWidths: const {0: FlexColumnWidth(5), 1: FlexColumnWidth(4), 2: FlexColumnWidth(4)},
              border: TableBorder(horizontalInside: BorderSide(color: scheme.onSurface.withValues(alpha: 0.06))),
              children: [
                TableRow(children: [
                  const SizedBox.shrink(),
                  cell('STANDARD', lit: !isGreen, color: GlassConstants.neonCyan, head: true),
                  cell('GREEN', lit: isGreen, color: GlassConstants.neonGreen, head: true),
                ]),
                for (final (what, std, green) in rows)
                  TableRow(children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      child: Text(what, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface)),
                    ),
                    cell(std, lit: !isGreen, color: GlassConstants.neonCyan),
                    cell(green, lit: isGreen, color: GlassConstants.neonGreen),
                  ]),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text('Right now', style: theme.textTheme.labelMedium),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _NowChip(
            icon: predictionBlocked ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
            text: predictionBlocked ? 'Prediction paused' : 'Prediction running',
            color: predictionBlocked ? GlassConstants.neonAmber : GlassConstants.neonGreen,
          ),
          _NowChip(
            icon: safetyBlocked ? Icons.gpp_maybe_rounded : Icons.verified_user_outlined,
            text: safetyBlocked ? 'Safety hold' : 'Safety clear',
            color: safetyBlocked ? GlassConstants.neonRed : GlassConstants.neonGreen,
          ),
          _NowChip(
            icon: Icons.timer_outlined,
            text: 'Checking every ${_every(isGreen ? _greenSeconds : _standardSeconds)}',
            color: isGreen ? GlassConstants.neonGreen : GlassConstants.neonCyan,
          ),
        ]),
      ]),
    );
  }
}

class _NowChip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _NowChip({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: GlassConstants.pillRadius,
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 8),
          Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
        ]),
      );
}

// ── Progress: daily ring, totals, milestones ──────────────────
class _ProgressCard extends StatelessWidget {
  final GreenStats stats;
  final bool isGreen;
  const _ProgressCard({required this.stats, required this.isGreen});

  static const _dailyGoalMinutes = 60;

  // Same thresholds as GreenStats.unlockedBadges.
  static const _milestones = [
    (1, 'Eco starter', 'first session'),
    (60, 'Power saver', '1 hour'),
    (300, 'Green advocate', '5 hours'),
    (600, 'Green champion', '10 hours'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final todayPct = (stats.todayMinutes / _dailyGoalMinutes).clamp(0.0, 1.0);

    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Your green time', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(isGreen ? 'Counting this session now.' : 'Counted while green mode is on.', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 20),
        Row(children: [
          SizedBox.square(
            dimension: 116,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: todayPct),
              duration: Motion.of(context, Motion.chart),
              curve: Motion.ease,
              builder: (_, v, __) => CustomPaint(
                painter: _RingPainter(v, GlassConstants.neonGreen, scheme.onSurface.withValues(alpha: 0.08)),
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${stats.todayMinutes}', style: _mono(26, scheme.onSurface)),
                    Text('of $_dailyGoalMinutes min', style: _mono(10.5, scheme.onSurfaceVariant)),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Figure(value: _hm(stats.totalMinutes), label: 'Green in total'),
              const SizedBox(height: 14),
              _Figure(
                value: _fmtCount(stats.totalMinutes * _skippedPerMinute),
                label: 'Engine checks skipped',
              ),
              const SizedBox(height: 14),
              Text(
                todayPct >= 1 ? 'Daily goal reached.' : '${(todayPct * 100).round()}% of today\'s goal',
                style: theme.textTheme.bodySmall?.copyWith(color: todayPct >= 1 ? GlassConstants.neonGreen : null),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 28),
        Text('Milestones', style: theme.textTheme.labelMedium),
        const SizedBox(height: 14),
        _MilestoneTrack(total: stats.totalMinutes, milestones: _milestones),
      ]),
    );
  }
}

class _Figure extends StatelessWidget {
  final String value, label;
  const _Figure({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AnimatedNumber(value, style: _mono(20, scheme.onSurface)),
      const SizedBox(height: 2),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color, track;
  _RingPainter(this.value, this.color, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false,
        Paint()..color = track..style = PaintingStyle.stroke..strokeWidth = stroke);
    if (value > 0) {
      canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value, false,
          Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = stroke..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color || old.track != track;
}

/// The four badges as stops on one line, filled up to the time spent green.
class _MilestoneTrack extends StatelessWidget {
  final int total;
  final List<(int, String, String)> milestones;
  const _MilestoneTrack({required this.total, required this.milestones});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = milestones.length;
    // Stops are evenly spaced; the fill moves between them by the share of each step done.
    var reached = 0.0;
    for (var i = 0; i < n; i++) {
      final lo = i == 0 ? 0 : milestones[i - 1].$1;
      final hi = milestones[i].$1;
      if (total >= hi) {
        reached = i.toDouble();
      } else {
        if (i > 0) reached = (i - 1) + (total - lo) / (hi - lo);
        break;
      }
    }
    final frac = n == 1 ? 1.0 : (reached / (n - 1)).clamp(0.0, 1.0);

    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final step = w / n;
      return SizedBox(
        height: 78,
        child: Stack(clipBehavior: Clip.none, children: [
          // Track between the first and last stop centres.
          Positioned(
            left: step / 2, right: step / 2, top: 10,
            child: Container(height: 3, decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(2))),
          ),
          Positioned(
            left: step / 2, top: 10,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: frac),
              duration: Motion.of(context, Motion.chart),
              curve: Motion.ease,
              builder: (_, v, __) => Container(
                width: (w - step) * v, height: 3,
                decoration: BoxDecoration(color: GlassConstants.neonGreen, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
          for (var i = 0; i < n; i++)
            Positioned(
              left: step * i, width: step, top: 0,
              child: Builder(builder: (context) {
                final (mins, name, req) = milestones[i];
                final got = total >= mins;
                return Tooltip(
                  message: got ? '$name: unlocked' : '$name: reach $req of green time',
                  child: Column(children: [
                    Container(
                      width: 22, height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: got ? GlassConstants.neonGreen : Theme.of(context).scaffoldBackgroundColor,
                        border: Border.all(color: got ? GlassConstants.neonGreen : scheme.onSurface.withValues(alpha: 0.2), width: 2),
                      ),
                      child: Icon(got ? Icons.check_rounded : Icons.lock_outline_rounded, size: 12,
                          color: got ? const Color(0xFF08090B) : scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    Text(name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: got ? scheme.onSurface : scheme.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    Text(req, style: _mono(10.5, scheme.onSurfaceVariant)),
                  ]),
                );
              }),
            ),
        ]),
      );
    });
  }
}
