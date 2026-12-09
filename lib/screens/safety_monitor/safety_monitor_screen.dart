// ============================================================
//  screens/safety_monitor/safety_monitor_screen.dart
//  Module 7 – Safety Monitor  (v3: instrument panel)
//  A verdict band with a two-ring gauge and the live rule check,
//  a thermometer column and a battery cell, and the thermal limit
//  set on a heat-graded scale. A RAM module drawing with the RAM
//  limit: at or over it ZARI stops predicting (2026-11-30).
// ============================================================

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/motion/motion.dart';
import '../../models/ram_metrics.dart';
import '../../services/safety_settings_service.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/status_indicator.dart';

/// Green below 85% of the limit, amber up to it, red at or over it.
Color _heat(double? temp, double limit) {
  if (temp == null) return GlassConstants.neonCyan;
  if (temp >= limit) return GlassConstants.neonRed;
  if (temp >= limit * 0.85) return GlassConstants.neonAmber;
  return GlassConstants.neonGreen;
}

class SafetyMonitorScreen extends ConsumerWidget {
  const SafetyMonitorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final safety   = ref.watch(systemMonitorProvider).safetyState;
    final settings = ref.watch(safetySettingsProvider);
    final blocked  = safety.isBlocked;

    return PageScaffold(
      id: 'safety',
      header: PageHeader(
        eyebrow: 'Monitor',
        title: 'Safety',
        subtitle: blocked
            ? (safety.reason == SafetyReason.ram
                ? 'Predictions are paused until RAM use drops under its limit.'
                : 'Preloading is paused until every reading is back inside its limit.')
            : 'ZARI preloads only while the CPU runs cool, the battery has charge to spare and RAM has room.',
        actions: [
          StatusIndicator(
            status: blocked ? SystemStatus.blocked : SystemStatus.running,
            label: blocked ? (safety.reason == SafetyReason.ram ? 'Predictions paused' : 'Preloading paused') : 'All clear',
          ),
        ],
      ),
      sections: [
        _VerdictBand(safety: safety),
        SplitRow(
          breakpoint: 860,
          flex: const [5, 4],
          children: [
            _ThermalCard(safety: safety),
            _BatteryCard(safety: safety),
          ],
        ),
        _MemoryCard(
          safety: safety,
          ram: ref.watch(systemMonitorProvider.select((m) => m.ramMetrics)),
          onLimitChanged: (v) => ref.read(safetySettingsProvider.notifier).setRamThreshold(v),
        ),
        settings.when(
          loading: () => const SizedBox.shrink(),
          error: (_, __) => const SizedBox.shrink(),
          data: (cfg) => _LimitCard(
            settings: cfg,
            currentTemp: safety.currentTemp,
            onTempChanged: (v) => ref.read(safetySettingsProvider.notifier).setTempThreshold(v),
            onReset: () => ref.read(safetySettingsProvider.notifier).resetToDefaults(),
          ),
        ),
      ],
    );
  }
}

// ── Verdict band ──────────────────────────────────────────────
class _VerdictBand extends StatelessWidget {
  final SafetyState safety;
  const _VerdictBand({required this.safety});

  @override
  Widget build(BuildContext context) {
    final theme   = Theme.of(context);
    final isDark  = theme.brightness == Brightness.dark;
    final blocked = safety.isBlocked;
    final accent  = blocked ? GlassConstants.neonRed : GlassConstants.neonGreen;
    final temp    = safety.currentTemp;
    final batt    = safety.currentBattery;

    final ram     = safety.currentRam;

    final tempOk = (temp ?? 0) < safety.tempThreshold;
    final battOk = (batt ?? 100) >= safety.batteryThreshold || safety.isPluggedIn == true;
    final ramOk  = ram == null || ram < safety.ramThreshold;

    final verdict = !blocked
        ? 'Safe to preload'
        : switch (safety.reason) {
            SafetyReason.temperature => 'Too hot to preload',
            SafetyReason.ram => 'RAM too full to predict',
            _ => 'Battery too low to preload',
          };
    final detail = !blocked
        ? 'Every reading is inside its limit, so the engine keeps predicting and warming your next apps.'
        : switch (safety.reason) {
            SafetyReason.temperature =>
              'The CPU is at ${temp?.toStringAsFixed(1)} °C, at or over the ${safety.tempThreshold.toStringAsFixed(0)} °C limit. ZARI resumes on its own once it cools.',
            SafetyReason.ram =>
              'RAM is ${ram?.toStringAsFixed(0)}% full, at or over the ${safety.ramThreshold.toStringAsFixed(0)}% limit. ZARI stops predicting and preloading until it drops, so it does not add to the load.',
            _ =>
              'The battery is at ${batt?.toStringAsFixed(0)}%, under the ${safety.batteryThreshold.toStringAsFixed(0)}% floor and not charging. Plug in and ZARI resumes straight away.',
          };

    final ring = _VerdictRing(
      tempFrac: temp == null ? 0 : (temp / safety.tempThreshold).clamp(0.0, 1.0),
      battFrac: batt == null ? 0 : (batt / 100).clamp(0.0, 1.0),
      tempColor: _heat(temp, safety.tempThreshold),
      battColor: battOk ? GlassConstants.neonCyan : GlassConstants.neonRed,
      icon: blocked ? Icons.gpp_maybe_rounded : Icons.verified_user_rounded,
      accent: accent,
    );

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(blocked ? 'PAUSED' : 'ACTIVE',
            style: GoogleFonts.dmMono(fontSize: 11, letterSpacing: 2.4, fontWeight: FontWeight.w500, color: accent)),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.slide),
          child: Text(verdict, key: ValueKey(verdict),
              style: theme.textTheme.displaySmall?.copyWith(fontSize: 34, height: 1.1, letterSpacing: -0.8)),
        ),
        const SizedBox(height: 10),
        Text(detail, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.5)),
      ],
    );

    final rules = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Rule check', style: theme.textTheme.labelMedium),
        const SizedBox(height: 10),
        _RuleRow(
          ok: tempOk,
          rule: 'CPU under ${safety.tempThreshold.toStringAsFixed(0)} °C',
          reading: temp == null ? 'no sensor' : '${temp.toStringAsFixed(1)} °C',
        ),
        const SizedBox(height: 8),
        _RuleRow(
          ok: battOk,
          rule: 'Battery at least ${safety.batteryThreshold.toStringAsFixed(0)}% or plugged in',
          reading: batt == null ? 'no battery' : '${batt.toStringAsFixed(0)}%',
        ),
        const SizedBox(height: 8),
        _RuleRow(
          ok: ramOk,
          rule: 'RAM under ${safety.ramThreshold.toStringAsFixed(0)}%',
          reading: ram == null ? 'no reading' : '${ram.toStringAsFixed(0)}%',
        ),
        if (safety.isPluggedIn != null) ...[
          const SizedBox(height: 8),
          _RuleRow(
            ok: true,
            neutral: !safety.isPluggedIn!,
            rule: 'Power',
            reading: safety.isPluggedIn! ? 'plugged in' : 'on battery',
          ),
        ],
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
            accent.withValues(alpha: isDark ? 0.16 : 0.10),
            isDark ? GlassConstants.darkCard : GlassConstants.cardBackground,
          ],
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 760) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [SizedBox.square(dimension: 120, child: ring), const SizedBox(width: 20), Expanded(child: words)]),
            const SizedBox(height: 24),
            rules,
          ]);
        }
        return Row(children: [
          SizedBox.square(dimension: 156, child: ring),
          const SizedBox(width: 32),
          Expanded(flex: 5, child: words),
          const SizedBox(width: 32),
          Expanded(flex: 3, child: rules),
        ]);
      }),
    );
  }
}

class _RuleRow extends StatelessWidget {
  final bool ok;
  final bool neutral;
  final String rule, reading;
  const _RuleRow({required this.ok, required this.rule, required this.reading, this.neutral = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = neutral ? scheme.onSurfaceVariant : (ok ? GlassConstants.neonGreen : GlassConstants.neonRed);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.04),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
      ),
      child: Row(children: [
        Icon(neutral ? Icons.power_outlined : (ok ? Icons.check_circle_rounded : Icons.cancel_rounded), size: 16, color: c),
        const SizedBox(width: 10),
        Expanded(child: Text(rule, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurface))),
        Text(reading, style: GoogleFonts.dmMono(fontSize: 12, color: c)),
      ]),
    );
  }
}

/// Outer ring: CPU temperature as a share of its limit. Inner ring: battery.
class _VerdictRing extends StatelessWidget {
  final double tempFrac, battFrac;
  final Color tempColor, battColor, accent;
  final IconData icon;
  const _VerdictRing({
    required this.tempFrac, required this.battFrac,
    required this.tempColor, required this.battColor,
    required this.icon, required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: tempFrac),
      duration: Motion.of(context, Motion.chart),
      curve: Motion.ease,
      builder: (_, t, __) => TweenAnimationBuilder<double>(
        tween: Tween(end: battFrac),
        duration: Motion.of(context, Motion.chart),
        curve: Motion.ease,
        builder: (_, b, __) => CustomPaint(
          painter: _RingPainter(t, b, tempColor, battColor, track),
          child: Center(
            child: Container(
              width: 52, height: 52,
              decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), shape: BoxShape.circle),
              child: Icon(icon, color: accent, size: 26),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double temp, batt;
  final Color tempColor, battColor, track;
  _RingPainter(this.temp, this.batt, this.tempColor, this.battColor, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    const start = math.pi * 0.75, sweep = math.pi * 1.5; // 270° open at the bottom
    void arc(double radius, double width, double frac, Color color) {
      final rect = Rect.fromCircle(center: c, radius: radius);
      final p = Paint()..style = PaintingStyle.stroke..strokeWidth = width..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, start, sweep, false, p..color = track);
      if (frac > 0) canvas.drawArc(rect, start, sweep * frac, false, p..color = color);
    }
    arc(r - 6, 10, temp, tempColor);
    arc(r - 24, 6, batt, battColor);
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.temp != temp || o.batt != batt || o.tempColor != tempColor || o.battColor != battColor || o.track != track;
}

// ── Thermometer ───────────────────────────────────────────────
class _ThermalCard extends StatelessWidget {
  final SafetyState safety;
  const _ThermalCard({required this.safety});

  static const _lo = 20.0, _hi = 100.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final temp  = safety.currentTemp;
    final limit = safety.tempThreshold;
    final color = _heat(temp, limit);
    final headroom = temp == null ? null : limit - temp;

    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: SizedBox(
        height: 260,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 92,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: temp ?? _lo),
              duration: Motion.of(context, Motion.live),
              curve: Motion.ease,
              builder: (_, v, __) => CustomPaint(
                painter: _ThermoPainter(
                  frac: ((v - _lo) / (_hi - _lo)).clamp(0.0, 1.0),
                  limitFrac: ((limit - _lo) / (_hi - _lo)).clamp(0.0, 1.0),
                  color: color,
                  track: theme.colorScheme.onSurface.withValues(alpha: 0.07),
                  ink: theme.colorScheme.onSurfaceVariant,
                  lo: _lo, hi: _hi,
                ),
              ),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.thermostat_rounded, size: 16, color: color),
                  const SizedBox(width: 8),
                  Text('CPU temperature', style: theme.textTheme.labelMedium),
                ]),
                const Spacer(),
                AnimatedNumber(
                  temp != null ? temp.toStringAsFixed(1) : '—',
                  duration: Motion.chart,
                  style: theme.textTheme.displayLarge?.copyWith(fontSize: 64, height: 1, letterSpacing: -2, color: color),
                ),
                Text('°C now', style: theme.textTheme.bodyMedium),
                const Spacer(),
                _Fact(
                  label: 'Headroom',
                  value: headroom == null ? 'no sensor' : headroom > 0 ? '${headroom.toStringAsFixed(1)} °C' : 'none',
                  color: color,
                ),
                const SizedBox(height: 8),
                _Fact(label: 'Limit', value: '${limit.toStringAsFixed(0)} °C'),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _ThermoPainter extends CustomPainter {
  final double frac, limitFrac, lo, hi;
  final Color color, track, ink;
  _ThermoPainter({required this.frac, required this.limitFrac, required this.color, required this.track, required this.ink, required this.lo, required this.hi});

  @override
  void paint(Canvas canvas, Size size) {
    const tubeW = 18.0, bulbR = 17.0;
    final cx = 26.0;
    final top = 8.0, bottom = size.height - bulbR * 2 - 2;
    final tube = RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - tubeW / 2, top, cx + tubeW / 2, bottom + bulbR), const Radius.circular(tubeW / 2));
    final bulb = Offset(cx, size.height - bulbR - 2);

    final fill = Paint()..color = track;
    canvas.drawRRect(tube, fill);
    canvas.drawCircle(bulb, bulbR, fill);

    final y = bottom - (bottom - top) * frac;
    final liquid = Paint()..color = color;
    canvas.drawRRect(RRect.fromRectAndRadius(
      Rect.fromLTRB(cx - tubeW / 2 + 4, y, cx + tubeW / 2 - 4, bottom + bulbR), const Radius.circular(6)), liquid);
    canvas.drawCircle(bulb, bulbR - 4, liquid);

    // Scale every 10 °C, labelled every 20.
    final tick = Paint()..color = ink.withValues(alpha: 0.5)..strokeWidth = 1;
    for (var t = lo; t <= hi; t += 10) {
      final ty = bottom - (bottom - top) * ((t - lo) / (hi - lo));
      final major = t % 20 == 0;
      canvas.drawLine(Offset(cx + tubeW / 2 + 6, ty), Offset(cx + tubeW / 2 + (major ? 16 : 11), ty), tick);
      if (major) {
        final tp = TextPainter(
          text: TextSpan(text: t.toStringAsFixed(0), style: GoogleFonts.dmMono(fontSize: 10, color: ink)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(cx + tubeW / 2 + 20, ty - tp.height / 2));
      }
    }

    // The limit: a red rule through the tube.
    final ly = bottom - (bottom - top) * limitFrac;
    canvas.drawLine(Offset(cx - tubeW / 2 - 6, ly), Offset(cx + tubeW / 2 + 16, ly),
        Paint()..color = GlassConstants.neonRed..strokeWidth = 2..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_ThermoPainter o) => o.frac != frac || o.limitFrac != limitFrac || o.color != color || o.ink != ink || o.track != track;
}

// ── Battery cell ──────────────────────────────────────────────
class _BatteryCard extends StatelessWidget {
  final SafetyState safety;
  const _BatteryCard({required this.safety});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final batt  = safety.currentBattery;
    final floor = safety.batteryThreshold;
    final ok    = (batt ?? 100) >= floor;
    final color = ok ? GlassConstants.neonCyan : GlassConstants.neonRed;
    final plugged = safety.isPluggedIn;

    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: SizedBox(
        height: 260,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.battery_charging_full_rounded, size: 16, color: color),
              const SizedBox(width: 8),
              Text('Battery', style: theme.textTheme.labelMedium),
              const Spacer(),
              if (plugged != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (plugged ? GlassConstants.neonGreen : theme.colorScheme.onSurfaceVariant).withValues(alpha: 0.12),
                    borderRadius: GlassConstants.pillRadius,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(plugged ? Icons.power_rounded : Icons.power_off_rounded, size: 13,
                        color: plugged ? GlassConstants.neonGreen : theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 5),
                    Text(plugged ? 'Plugged in' : 'On battery',
                        style: theme.textTheme.labelSmall?.copyWith(
                            color: plugged ? GlassConstants.neonGreen : theme.colorScheme.onSurfaceVariant)),
                  ]),
                ),
            ]),
            const Spacer(),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              AnimatedNumber(
                batt != null ? batt.toStringAsFixed(0) : '—',
                duration: Motion.chart,
                style: theme.textTheme.displayLarge?.copyWith(fontSize: 64, height: 1, letterSpacing: -2, color: color),
              ),
              const SizedBox(width: 6),
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('%', style: theme.textTheme.titleLarge)),
            ]),
            const SizedBox(height: 20),
            SizedBox(
              height: 64,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: (batt ?? 0) / 100),
                duration: Motion.of(context, Motion.live),
                curve: Motion.ease,
                builder: (_, v, __) => CustomPaint(
                  size: Size.infinite,
                  painter: _CellPainter(
                    level: v.clamp(0.0, 1.0),
                    floor: (floor / 100).clamp(0.0, 1.0),
                    color: color,
                    track: theme.colorScheme.onSurface.withValues(alpha: 0.07),
                    outline: theme.colorScheme.onSurface.withValues(alpha: 0.22),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              batt == null
                  ? 'No battery found: this rule never pauses preloading.'
                  : 'Preloading pauses under ${floor.toStringAsFixed(0)}% (the red mark).',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _CellPainter extends CustomPainter {
  final double level, floor;
  final Color color, track, outline;
  _CellPainter({required this.level, required this.floor, required this.color, required this.track, required this.outline});

  @override
  void paint(Canvas canvas, Size size) {
    const nub = 8.0, pad = 5.0, gap = 4.0, segs = 10;
    final body = Rect.fromLTWH(0, 0, size.width - nub - 2, size.height);
    canvas.drawRRect(RRect.fromRectAndRadius(body, const Radius.circular(12)),
        Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = outline);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(body.right + 2, size.height * 0.3, nub, size.height * 0.4), const Radius.circular(3)),
      Paint()..color = outline);

    // Ten cells; the one the level ends in fills partly.
    final inner = body.deflate(pad);
    final segW = (inner.width - gap * (segs - 1)) / segs;
    for (var i = 0; i < segs; i++) {
      final x = inner.left + i * (segW + gap);
      final r = Rect.fromLTWH(x, inner.top, segW, inner.height);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)), Paint()..color = track);
      final f = (level * segs - i).clamp(0.0, 1.0);
      if (f > 0) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, inner.top, segW * f, inner.height), const Radius.circular(5)),
            Paint()..color = color);
      }
    }

    final fx = inner.left + inner.width * floor;
    canvas.drawLine(Offset(fx, -4), Offset(fx, size.height + 4),
        Paint()..color = GlassConstants.neonRed..strokeWidth = 2..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_CellPainter o) => o.level != level || o.floor != floor || o.color != color || o.track != track || o.outline != outline;
}

class _Fact extends StatelessWidget {
  final String label, value;
  final Color? color;
  const _Fact({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(children: [
      Text(label, style: theme.textTheme.bodyMedium),
      const SizedBox(width: 8),
      Expanded(child: Divider(color: theme.colorScheme.onSurface.withValues(alpha: 0.08))),
      const SizedBox(width: 8),
      Text(value, style: GoogleFonts.dmMono(fontSize: 13, color: color ?? theme.colorScheme.onSurface)),
    ]);
  }
}

// ── Memory: RAM module + RAM limit ────────────────────────────
/// Green below 90% of the limit, amber up to it, red at or over it.
Color _load(double? ram, double limit) {
  if (ram == null) return GlassConstants.neonCyan;
  if (ram >= limit) return GlassConstants.neonRed;
  if (ram >= limit * 0.9) return GlassConstants.neonAmber;
  return GlassConstants.neonGreen;
}

class _MemoryCard extends StatefulWidget {
  final SafetyState safety;
  final RamMetrics? ram;
  final ValueChanged<double> onLimitChanged;
  const _MemoryCard({required this.safety, required this.ram, required this.onLimitChanged});

  @override
  State<_MemoryCard> createState() => _MemoryCardState();
}

class _MemoryCardState extends State<_MemoryCard> {
  static const _min = 50.0, _max = 95.0;
  late double _limit = widget.safety.ramThreshold;

  @override
  void didUpdateWidget(_MemoryCard old) {
    super.didUpdateWidget(old);
    if (old.safety.ramThreshold != widget.safety.ramThreshold) _limit = widget.safety.ramThreshold;
  }

  void _commit(double v) {
    setState(() => _limit = v);
    widget.onLimitChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final scheme = theme.colorScheme;
    final m      = widget.ram;
    final used   = widget.safety.currentRam ?? m?.usagePercent;
    final color  = _load(used, _limit);
    final roomGb = (used == null || m == null) ? null : (_limit - used) / 100 * m.totalGb;
    final isDefault = _limit.round() == SafetySettings.defaultRamPct.round();

    final module = SizedBox(
      height: 150,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: (used ?? 0) / 100),
        duration: Motion.of(context, Motion.live),
        curve: Motion.ease,
        builder: (_, v, __) => CustomPaint(
          size: Size.infinite,
          painter: _RamStickPainter(
            level: v.clamp(0.0, 1.0),
            limit: (_limit / 100).clamp(0.0, 1.0),
            color: color,
            board: scheme.onSurface.withValues(alpha: 0.05),
            outline: scheme.onSurface.withValues(alpha: 0.22),
            chipIdle: scheme.onSurface.withValues(alpha: 0.09),
            pin: GlassConstants.neonAmber.withValues(alpha: 0.7),
            ink: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );

    final reading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          Icon(Icons.memory_rounded, size: 16, color: color),
          const SizedBox(width: 8),
          Text('Memory', style: theme.textTheme.labelMedium),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          AnimatedNumber(
            used != null ? used.toStringAsFixed(0) : '—',
            duration: Motion.chart,
            style: theme.textTheme.displayLarge?.copyWith(fontSize: 64, height: 1, letterSpacing: -2, color: color),
          ),
          const SizedBox(width: 6),
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('% in use', style: theme.textTheme.titleMedium)),
        ]),
        const SizedBox(height: 16),
        _Fact(label: 'In use', value: m == null ? 'no reading' : '${m.usedGb.toStringAsFixed(1)} of ${m.totalGb.toStringAsFixed(1)} GB'),
        const SizedBox(height: 8),
        _Fact(
          label: 'Room before the limit',
          value: roomGb == null ? 'no reading' : roomGb > 0 ? '${roomGb.toStringAsFixed(1)} GB' : 'none',
          color: color,
        ),
      ],
    );

    final control = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('RAM limit', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('At or over this much RAM in use, ZARI stops predicting and preloading. It resumes on its own once RAM drops.',
                  style: theme.textTheme.bodyMedium),
            ]),
          ),
          const SizedBox(width: 16),
          Text('${_limit.round()}%',
              style: theme.textTheme.headlineMedium?.copyWith(color: color, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 10),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 8,
            activeTrackColor: color,
            inactiveTrackColor: scheme.onSurface.withValues(alpha: 0.08),
            thumbColor: scheme.onSurface,
            overlayColor: scheme.onSurface.withValues(alpha: 0.08),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11, elevation: 3),
            tickMarkShape: SliderTickMarkShape.noTickMark,
          ),
          child: Slider(
            value: _limit.clamp(_min, _max),
            min: _min, max: _max, divisions: 45,
            label: '${_limit.round()}%',
            semanticFormatterCallback: (v) => 'RAM limit ${v.round()} percent',
            onChanged: (v) => setState(() => _limit = v),
            onChangeEnd: widget.onLimitChanged,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10, runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (v, name) in const [(70.0, 'Cautious'), (SafetySettings.defaultRamPct, 'Default'), (90.0, 'Relaxed')])
              ChoiceChip(
                label: Text('$name · ${v.round()}%'),
                selected: _limit.round() == v.round(),
                onSelected: (_) => _commit(v),
              ),
            if (!isDefault)
              TextButton.icon(
                onPressed: () => _commit(SafetySettings.defaultRamPct),
                icon: const Icon(Icons.restart_alt_rounded, size: 16),
                label: const Text('Reset to default'),
              ),
          ],
        ),
      ],
    );

    return GlassCard(
      padding: kCardPadding,
      child: LayoutBuilder(builder: (context, c) {
        final top = c.maxWidth < 760
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [reading, const SizedBox(height: 20), module])
            : Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(flex: 4, child: reading),
                const SizedBox(width: 32),
                Expanded(flex: 5, child: module),
              ]);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          top,
          const SizedBox(height: 20),
          Divider(color: scheme.onSurface.withValues(alpha: 0.08)),
          const SizedBox(height: 16),
          control,
        ]);
      }),
    );
  }
}

/// A RAM module drawn in vector: a board, gold contact pins with the key notch, and eight memory
/// chips that fill left to right with the share of RAM in use. The red line is the limit.
class _RamStickPainter extends CustomPainter {
  final double level, limit;
  final Color color, board, outline, chipIdle, pin, ink;
  _RamStickPainter({required this.level, required this.limit, required this.color, required this.board,
      required this.outline, required this.chipIdle, required this.pin, required this.ink});

  @override
  void paint(Canvas canvas, Size size) {
    const chips = 8, pinH = 16.0, pinW = 5.0, pinStep = 8.0, gap = 8.0;
    final w = math.min(size.width, 520.0);
    final pcb = Rect.fromLTWH((size.width - w) / 2, 4, w, size.height - pinH - 8);

    final boardShape = RRect.fromRectAndRadius(pcb, const Radius.circular(10));
    canvas.drawRRect(boardShape, Paint()..color = board);
    canvas.drawRRect(boardShape, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = outline);

    // Contact pins along the bottom edge, with the off-centre key notch.
    final notch = pcb.left + pcb.width * 0.42;
    final pinPaint = Paint()..color = pin;
    for (var x = pcb.left + 14; x + pinW <= pcb.right - 14; x += pinStep) {
      if ((x + pinW / 2 - notch).abs() < 7) continue;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, pcb.bottom, pinW, pinH), const Radius.circular(1.5)), pinPaint);
    }

    // Eight chips; the one the level ends in fills partly.
    final area = Rect.fromLTWH(pcb.left + 16, pcb.top + 16, pcb.width - 32, pcb.height * 0.5);
    final cw = (area.width - gap * (chips - 1)) / chips;
    for (var i = 0; i < chips; i++) {
      final r = Rect.fromLTWH(area.left + i * (cw + gap), area.top, cw, area.height);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..color = chipIdle);
      final f = (level * chips - i).clamp(0.0, 1.0);
      if (f > 0) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(r.left, r.top, r.width * f, r.height), const Radius.circular(4)),
            Paint()..color = color);
      }
    }

    // The limit: a red rule across the chip row, labelled underneath.
    final lx = area.left + area.width * limit;
    canvas.drawLine(Offset(lx, area.top - 6), Offset(lx, area.bottom + 6),
        Paint()..color = GlassConstants.neonRed..strokeWidth = 2..strokeCap = StrokeCap.round);
    final tp = TextPainter(
      text: TextSpan(text: 'limit ${(limit * 100).round()}%', style: GoogleFonts.dmMono(fontSize: 10, color: GlassConstants.neonRed)),
      textDirection: TextDirection.ltr,
    )..layout();
    final tx = (lx - tp.width / 2).clamp(pcb.left + 6, pcb.right - tp.width - 6);
    tp.paint(canvas, Offset(tx, area.bottom + 10));

    final label = TextPainter(
      text: TextSpan(text: 'RAM', style: GoogleFonts.dmMono(fontSize: 10, letterSpacing: 2, color: ink.withValues(alpha: 0.7))),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(pcb.left + 16, pcb.bottom - label.height - 8));
  }

  @override
  bool shouldRepaint(_RamStickPainter o) =>
      o.level != level || o.limit != limit || o.color != color || o.board != board || o.outline != outline ||
      o.chipIdle != chipIdle || o.pin != pin || o.ink != ink;
}

// ── Thermal limit ─────────────────────────────────────────────
class _LimitCard extends StatefulWidget {
  final SafetySettings settings;
  final double? currentTemp;
  final ValueChanged<double> onTempChanged;
  final VoidCallback onReset;

  const _LimitCard({
    required this.settings,
    required this.currentTemp,
    required this.onTempChanged,
    required this.onReset,
  });

  @override
  State<_LimitCard> createState() => _LimitCardState();
}

class _LimitCardState extends State<_LimitCard> {
  static const _min = 30.0, _max = 80.0;
  late double _temp = widget.settings.tempThresholdC;

  @override
  void didUpdateWidget(_LimitCard old) {
    super.didUpdateWidget(old);
    if (old.settings.tempThresholdC != widget.settings.tempThresholdC) {
      _temp = widget.settings.tempThresholdC;
    }
  }

  String get _zone => _temp <= 50 ? 'Cautious' : _temp <= 65 ? 'Balanced' : 'Performance';
  Color get _zoneColor => _temp <= 50 ? GlassConstants.neonGreen : _temp <= 65 ? GlassConstants.neonAmber : GlassConstants.neonRed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = widget.currentTemp;
    final isDefault = _temp.round() == SafetySettings.defaultTempC.round();

    return GlassCard(
      padding: kCardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Thermal limit', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text('Preloading pauses at this CPU temperature and resumes once it is cooler.',
                    style: theme.textTheme.bodyMedium),
              ]),
            ),
            const SizedBox(width: 16),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${_temp.round()} °C',
                  style: theme.textTheme.headlineMedium?.copyWith(color: _zoneColor, fontWeight: FontWeight.w600)),
              Text(_zone, style: theme.textTheme.labelMedium),
            ]),
          ]),
          const SizedBox(height: 22),
          LayoutBuilder(builder: (context, c) {
            // Slider thumb travels inside 24 px insets, so the scale matches it.
            const inset = 24.0;
            final w = c.maxWidth - inset * 2;
            double x(double t) => inset + w * ((t - _min) / (_max - _min)).clamp(0.0, 1.0);
            return SizedBox(
              height: 64,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                  left: inset, right: inset, top: 20, height: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: GlassConstants.pillRadius,
                      gradient: const LinearGradient(colors: [
                        GlassConstants.neonGreen, GlassConstants.neonAmber, GlassConstants.neonRed,
                      ], stops: [0.3, 0.65, 1]),
                    ),
                  ),
                ),
                if (now != null && now >= _min && now <= _max)
                  Positioned(
                    left: x(now) - 30, width: 60, top: 0,
                    child: Column(children: [
                      Text('now', style: GoogleFonts.dmMono(fontSize: 10, color: scheme.onSurfaceVariant)),
                      Container(width: 2, height: 10, color: scheme.onSurface),
                    ]),
                  ),
                Positioned(
                  left: 0, right: 0, top: 0, height: 48,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 8,
                      activeTrackColor: Colors.transparent,
                      inactiveTrackColor: Colors.transparent,
                      thumbColor: scheme.onSurface,
                      overlayColor: scheme.onSurface.withValues(alpha: 0.08),
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11, elevation: 3),
                      showValueIndicator: ShowValueIndicator.never,
                      tickMarkShape: SliderTickMarkShape.noTickMark,
                    ),
                    child: Slider(
                      value: _temp.clamp(_min, _max),
                      min: _min, max: _max, divisions: 50,
                      label: '${_temp.round()} °C',
                      onChanged: (v) => setState(() => _temp = v),
                      onChangeEnd: widget.onTempChanged,
                    ),
                  ),
                ),
                for (final t in const [30.0, 40.0, 50.0, 60.0, 70.0, 80.0])
                  Positioned(
                    left: x(t) - 20, width: 40, top: 44,
                    child: Text('${t.round()}°', textAlign: TextAlign.center,
                        style: GoogleFonts.dmMono(fontSize: 10, color: scheme.onSurfaceVariant)),
                  ),
              ]),
            );
          }),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10, runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (t, name) in const [(50.0, 'Cautious'), (65.0, 'Balanced'), (SafetySettings.defaultTempC, 'Default')])
                ChoiceChip(
                  label: Text('$name · ${t.round()} °C'),
                  selected: _temp.round() == t.round(),
                  onSelected: (_) {
                    setState(() => _temp = t);
                    widget.onTempChanged(t);
                  },
                ),
              if (!isDefault)
                TextButton.icon(
                  onPressed: () {
                    setState(() => _temp = SafetySettings.defaultTempC);
                    widget.onReset();
                  },
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: const Text('Reset to default'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
