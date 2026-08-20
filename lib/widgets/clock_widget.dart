// ============================================================
//  widgets/clock_widget.dart
//  Enchanting animated clock with 4 selectable layouts.
//  Layouts: Analog, Digital Neon, Binary, Minimal
// ============================================================

import 'dart:math';
import 'dart:async';

import 'package:flutter/material.dart';

import '../core/constants/glass_constants.dart';

enum ClockStyle { analog, digitalNeon, binary, minimal }

// ── Main ClockWidget ──────────────────────────────────────────
class ClockWidget extends StatefulWidget {
  final ClockStyle style;
  const ClockWidget({super.key, required this.style});

  @override
  State<ClockWidget> createState() => _ClockWidgetState();
}

class _ClockWidgetState extends State<ClockWidget>
    with SingleTickerProviderStateMixin {
  late DateTime _now;
  Timer? _timer;
  late AnimationController _glowCtrl;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _glowCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _glowCtrl,
      builder: (_, __) {
        switch (widget.style) {
          case ClockStyle.analog:
            return _AnalogClock(now: _now, glow: _glowCtrl.value);
          case ClockStyle.digitalNeon:
            return _DigitalNeonClock(now: _now, glow: _glowCtrl.value);
          case ClockStyle.binary:
            return _BinaryClock(now: _now, glow: _glowCtrl.value);
          case ClockStyle.minimal:
            return _MinimalClock(now: _now);
        }
      },
    );
  }
}

// ── Clock style selector row ──────────────────────────────────
class ClockStyleSelector extends StatelessWidget {
  final ClockStyle selected;
  final ValueChanged<ClockStyle> onChanged;

  const ClockStyleSelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final styles = [
      (ClockStyle.analog,      Icons.radio_button_checked_rounded, 'Analog'),
      (ClockStyle.digitalNeon, Icons.display_settings_rounded,     'Neon'),
      (ClockStyle.binary,      Icons.code_rounded,                 'Binary'),
      (ClockStyle.minimal,     Icons.horizontal_rule_rounded,      'Minimal'),
    ];

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: styles.map((entry) {
        final (style, icon, label) = entry;
        final isSelected = style == selected;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Tooltip(
            message: label,
            child: GestureDetector(
              onTap: () => onChanged(style),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? GlassConstants.neonViolet.withValues(alpha: 0.2)
                      : (isDark ? const Color(0xFF1C1F3A) : Colors.white),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? GlassConstants.neonViolet
                        : (isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak),
                    width: isSelected ? 1.5 : 1,
                  ),
                  boxShadow: isSelected
                      ? [BoxShadow(
                          color: GlassConstants.neonViolet.withValues(alpha: 0.3),
                          blurRadius: 8,
                        )]
                      : [],
                ),
                child: Icon(
                  icon,
                  size: 16,
                  color: isSelected
                      ? GlassConstants.neonViolet
                      : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  1. ANALOG CLOCK
// ══════════════════════════════════════════════════════════════
class _AnalogClock extends StatelessWidget {
  final DateTime now;
  final double glow;
  const _AnalogClock({required this.now, required this.glow});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 140,
      child: Center(
        child: CustomPaint(
          size: const Size(130, 130),
          painter: _AnalogClockPainter(now: now, glow: glow),
        ),
      ),
    );
  }
}

class _AnalogClockPainter extends CustomPainter {
  final DateTime now;
  final double glow;
  const _AnalogClockPainter({required this.now, required this.glow});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final glowAlpha = 0.3 + glow * 0.35;

    // Outer ring glow
    canvas.drawCircle(
      center, radius,
      Paint()
        ..color = GlassConstants.neonViolet.withValues(alpha: glowAlpha * 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    // Face
    canvas.drawCircle(
      center, radius - 2,
      Paint()
        ..color = const Color(0xFF0D0E1A)
        ..style = PaintingStyle.fill,
    );

    // Border
    canvas.drawCircle(
      center, radius - 2,
      Paint()
        ..color = GlassConstants.neonViolet.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Tick marks
    for (int i = 0; i < 60; i++) {
      final angle = (i * 6) * pi / 180;
      final isHour = i % 5 == 0;
      final outerR = radius - 4;
      final innerR = isHour ? radius - 14 : radius - 9;
      final start = Offset(
        center.dx + outerR * cos(angle - pi / 2),
        center.dy + outerR * sin(angle - pi / 2),
      );
      final end = Offset(
        center.dx + innerR * cos(angle - pi / 2),
        center.dy + innerR * sin(angle - pi / 2),
      );
      canvas.drawLine(
        start, end,
        Paint()
          ..color = isHour
              ? GlassConstants.neonCyan.withValues(alpha: 0.8)
              : GlassConstants.neonViolet.withValues(alpha: 0.3)
          ..strokeWidth = isHour ? 2 : 0.8
          ..strokeCap = StrokeCap.round,
      );
    }

    // Hour hand
    _drawHand(
      canvas, center,
      angle: ((now.hour % 12) * 30 + now.minute * 0.5) * pi / 180,
      length: radius * 0.5,
      color: GlassConstants.neonCyan,
      width: 3,
      glow: glow,
    );

    // Minute hand
    _drawHand(
      canvas, center,
      angle: now.minute * 6.0 * pi / 180,
      length: radius * 0.72,
      color: GlassConstants.neonViolet,
      width: 2,
      glow: glow,
    );

    // Second hand
    _drawHand(
      canvas, center,
      angle: now.second * 6.0 * pi / 180,
      length: radius * 0.80,
      color: GlassConstants.neonRed,
      width: 1,
      glow: glow,
    );

    // Center dot
    canvas.drawCircle(
      center, 4,
      Paint()
        ..color = GlassConstants.neonCyan
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 + glow * 4),
    );
    canvas.drawCircle(center, 3, Paint()..color = Colors.white);
  }

  void _drawHand(
    Canvas canvas,
    Offset center, {
    required double angle,
    required double length,
    required Color color,
    required double width,
    required double glow,
  }) {
    final end = Offset(
      center.dx + length * cos(angle - pi / 2),
      center.dy + length * sin(angle - pi / 2),
    );
    // Glow layer
    canvas.drawLine(
      center, end,
      Paint()
        ..color = color.withValues(alpha: 0.4 + glow * 0.2)
        ..strokeWidth = width + 3
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    // Main hand
    canvas.drawLine(
      center, end,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_AnalogClockPainter old) =>
      old.now != now || old.glow != glow;
}

// ══════════════════════════════════════════════════════════════
//  2. DIGITAL NEON CLOCK
// ══════════════════════════════════════════════════════════════
class _DigitalNeonClock extends StatelessWidget {
  final DateTime now;
  final double glow;
  const _DigitalNeonClock({required this.now, required this.glow});

  @override
  Widget build(BuildContext context) {
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final glowRadius = 8.0 + glow * 12.0;
    final color = GlassConstants.neonCyan;

    return Container(
      height: 140,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              _NeonDigits(text: hh, color: color, glow: glowRadius, fontSize: 52),
              _NeonColon(color: color, glow: glowRadius, blink: now.second % 2 == 0),
              _NeonDigits(text: mm, color: color, glow: glowRadius, fontSize: 52),
              const SizedBox(width: 6),
              _NeonDigits(text: ss, color: GlassConstants.neonViolet,
                  glow: glowRadius * 0.7, fontSize: 24),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _weekday(now.weekday).toUpperCase(),
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 10,
              letterSpacing: 4,
              color: GlassConstants.neonViolet.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }

  String _weekday(int d) => const ['', 'MONDAY', 'TUESDAY', 'WEDNESDAY',
      'THURSDAY', 'FRIDAY', 'SATURDAY', 'SUNDAY'][d];
}

class _NeonDigits extends StatelessWidget {
  final String text;
  final Color color;
  final double glow;
  final double fontSize;
  const _NeonDigits({
    required this.text,
    required this.color,
    required this.glow,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        color: color,
        shadows: [
          Shadow(color: color.withValues(alpha: 0.9), blurRadius: glow),
          Shadow(color: color.withValues(alpha: 0.5), blurRadius: glow * 2),
        ],
      ),
    );
  }
}

class _NeonColon extends StatelessWidget {
  final Color color;
  final double glow;
  final bool blink;
  const _NeonColon({required this.color, required this.glow, required this.blink});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: AnimatedOpacity(
        opacity: blink ? 1.0 : 0.2,
        duration: const Duration(milliseconds: 200),
        child: Text(
          ':',
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 52,
            fontWeight: FontWeight.w700,
            color: color,
            shadows: [Shadow(color: color, blurRadius: glow)],
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  3. BINARY CLOCK
// ══════════════════════════════════════════════════════════════
class _BinaryClock extends StatelessWidget {
  final DateTime now;
  final double glow;
  const _BinaryClock({required this.now, required this.glow});

  List<int> _toBinary(int val, int bits) =>
      List.generate(bits, (i) => (val >> (bits - 1 - i)) & 1);

  @override
  Widget build(BuildContext context) {
    final hh = _toBinary(now.hour,   6);
    final mm = _toBinary(now.minute, 6);
    final ss = _toBinary(now.second, 6);

    return SizedBox(
      height: 140,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _BinaryColumn(bits: hh, color: GlassConstants.neonCyan, label: 'HH', glow: glow),
                const SizedBox(width: 12),
                _BinaryColumn(bits: mm, color: GlassConstants.neonViolet, label: 'MM', glow: glow),
                const SizedBox(width: 12),
                _BinaryColumn(bits: ss, color: GlassConstants.neonGreen, label: 'SS', glow: glow),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${now.hour.toString().padLeft(2,'0')}:'
              '${now.minute.toString().padLeft(2,'0')}:'
              '${now.second.toString().padLeft(2,'0')}',
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                color: Color(0xFF6B6F9A),
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BinaryColumn extends StatelessWidget {
  final List<int> bits;
  final Color color;
  final String label;
  final double glow;
  const _BinaryColumn({
    required this.bits,
    required this.color,
    required this.label,
    required this.glow,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 9,
                color: color.withValues(alpha: 0.6),
                letterSpacing: 1)),
        const SizedBox(height: 4),
        ...bits.map((bit) => Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: bit == 1
                  ? color.withValues(alpha: 0.9)
                  : color.withValues(alpha: 0.08),
              boxShadow: bit == 1
                  ? [BoxShadow(
                      color: color.withValues(alpha: 0.6 + glow * 0.3),
                      blurRadius: 5 + glow * 3,
                    )]
                  : [],
            ),
          ),
        )),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  4. MINIMAL CLOCK
// ══════════════════════════════════════════════════════════════
class _MinimalClock extends StatelessWidget {
  final DateTime now;
  const _MinimalClock({required this.now});

  String _amPm() => now.hour < 12 ? 'AM' : 'PM';
  int _hour12() => now.hour % 12 == 0 ? 12 : now.hour % 12;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 140,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${_hour12().toString().padLeft(2,'0')}:${now.minute.toString().padLeft(2,'0')}',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 48,
                  fontWeight: FontWeight.w300,
                  color: isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(width: 6),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _amPm(),
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 12,
                      color: GlassConstants.neonViolet,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    ':${now.second.toString().padLeft(2,'0')}',
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 12,
                      color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: 180,
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                Colors.transparent,
                GlassConstants.neonViolet.withValues(alpha: 0.5),
                Colors.transparent,
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _dateLabel(),
            style: TextStyle(
              fontFamily: 'JetBrainsMono',
              fontSize: 10,
              letterSpacing: 3,
              color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  String _dateLabel() {
    const months = ['JAN','FEB','MAR','APR','MAY','JUN',
                    'JUL','AUG','SEP','OCT','NOV','DEC'];
    const days   = ['','MON','TUE','WED','THU','FRI','SAT','SUN'];
    return '${days[now.weekday]}  ${now.day}  ${months[now.month - 1]}  ${now.year}';
  }
}
