// lib/widgets/accuracy_chart_card.dart
// Interactive prediction accuracy trend graph (Line Graph) using fl_chart.
// Visualizes Correct (Green) vs. Incorrect (Red) predictions based on 7-minute launch verification.

import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';
import '../services/app_prefs_service.dart';
import '../core/motion/motion.dart';

class AccuracyChartCard extends StatefulWidget {
  final List<InferenceRecord> records;
  const AccuracyChartCard({super.key, required this.records});

  @override
  State<AccuracyChartCard> createState() => _AccuracyChartCardState();
}

class _AccuracyChartCardState extends State<AccuracyChartCard> {
  static bool _revealed = false;   // the draw-in plays once per session

  int? _touchedIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Show up to 15 recent predictions in chronological order (oldest to newest)
    final records = widget.records.take(15).toList().reversed.toList();

    if (records.isEmpty) {
      return _empty(theme, isDark);
    }

    // Tally metrics
    int correctCount = 0;
    int incorrectCount = 0;
    int evaluatingCount = 0;

    for (final r in records) {
      if (r.wasCorrect == true) {
        correctCount++;
      } else if (r.wasCorrect == false) {
        incorrectCount++;
      } else {
        evaluatingCount++;
      }
    }

    final evaluatedTotal = correctCount + incorrectCount;
    final accuracy = evaluatedTotal > 0 ? (correctCount / evaluatedTotal) : 1.0;
    final avgConf = records.map((r) => r.confidence).reduce((a, b) => a + b) / records.length;

    // Generate spots for Green Line (cumulative correct) and Red Line (cumulative incorrect)
    int runningCorrect = 0;
    int runningIncorrect = 0;
    final greenSpots = <FlSpot>[];
    final redSpots = <FlSpot>[];

    for (int i = 0; i < records.length; i++) {
      final r = records[i];
      if (r.wasCorrect == true) runningCorrect++;
      if (r.wasCorrect == false) runningIncorrect++;

      greenSpots.add(FlSpot(i.toDouble(), runningCorrect.toDouble()));
      redSpots.add(FlSpot(i.toDouble(), runningIncorrect.toDouble()));
    }

    final maxY = math.max(
      3.0,
      math.max(runningCorrect, runningIncorrect).toDouble() + 1.0,
    );

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(
          color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Row ──────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: GlassConstants.neonGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  color: GlassConstants.neonGreen,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PREDICTION ACCURACY GRAPH', style: theme.textTheme.labelSmall),
                  Text(
                    '7-Minute Launch Verification • Last ${records.length} Predictions',
                    style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11),
                  ),
                ],
              ),
              const Spacer(),
              // Legend
              _LegendDot(color: GlassConstants.neonGreen, label: 'Correct (<7m)'),
              const SizedBox(width: 14),
              _LegendDot(color: GlassConstants.neonRed, label: 'Missed (>7m)'),
              if (evaluatingCount > 0) ...[
                const SizedBox(width: 14),
                _LegendDot(color: GlassConstants.neonCyan, label: 'Evaluating (7m)'),
              ],
            ],
          ),
          const SizedBox(height: 20),

          // ── Summary Stats Bubbles ───────────────────────────
          Row(
            children: [
              _StatBubble(
                'ACCURACY',
                '${(accuracy * 100).toStringAsFixed(0)}%',
                GlassConstants.neonGreen,
              ),
              const SizedBox(width: 12),
              _StatBubble(
                'CORRECT',
                '$correctCount',
                GlassConstants.neonGreen,
              ),
              const SizedBox(width: 12),
              _StatBubble(
                'MISSED',
                '$incorrectCount',
                GlassConstants.neonRed,
              ),
              const SizedBox(width: 12),
              if (evaluatingCount > 0) ...[
                _StatBubble(
                  'EVALUATING',
                  '$evaluatingCount',
                  GlassConstants.neonCyan,
                ),
                const SizedBox(width: 12),
              ],
              _StatBubble(
                'AVG CONF',
                '${(avgConf * 100).toStringAsFixed(0)}%',
                GlassConstants.neonViolet,
              ),
            ],
          ),
          const SizedBox(height: 24),

          // ── Line Graph ──────────────────────────────────────
          SizedBox(
            height: 200,
            // Draws in left to right the first time it is shown in a session.
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: _revealed || Motion.reduced(context) ? 1 : 0, end: 1),
              duration: Motion.chart * 1.5,
              curve: Motion.ease,
              onEnd: () => _revealed = true,
              builder: (_, t, chart) => ClipRect(clipper: _RevealClipper(t), child: chart),
              child: LineChart(
              LineChartData(
                minX: 0,
                maxX: math.max(1.0, (records.length - 1).toDouble()),
                minY: 0,
                maxY: maxY,
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => const Color(0xFF12151A),
                    getTooltipItems: (touchedSpots) {
                      if (touchedSpots.isEmpty) return [];
                      final idx = touchedSpots.first.spotIndex;
                      if (idx < 0 || idx >= records.length) return [];
                      final r = records[idx];
                      final isCorrect = r.wasCorrect == true;
                      final isWrong = r.wasCorrect == false;
                      final statusStr = isCorrect
                          ? '✓ CORRECT (Opened <7m)'
                          : isWrong
                              ? '✗ MISSED (>7m expired)'
                              : '⏳ EVALUATING (within 7m)';
                      final statusColor = isCorrect
                          ? GlassConstants.neonGreen
                          : isWrong
                              ? GlassConstants.neonRed
                              : GlassConstants.neonCyan;

                      return [
                        LineTooltipItem(
                          '${r.predictedApp}\n',
                          const TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                          children: [
                            TextSpan(
                              text: 'Confidence: ${(r.confidence * 100).toStringAsFixed(1)}%\n',
                              style: const TextStyle(
                                fontSize: 10,
                                color: GlassConstants.neonViolet,
                              ),
                            ),
                            TextSpan(
                              text: statusStr,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ];
                    },
                  ),
                  touchCallback: (event, response) {
                    setState(() {
                      if (response?.lineBarSpots != null &&
                          response!.lineBarSpots!.isNotEmpty) {
                        _touchedIndex = response.lineBarSpots!.first.spotIndex;
                      } else {
                        _touchedIndex = null;
                      }
                    });
                  },
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 1,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: isDark
                        ? const Color(0xFF262B33).withValues(alpha: 0.5)
                        : GlassConstants.borderWeak,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      interval: 1,
                      getTitlesWidget: (val, _) {
                        final i = val.toInt();
                        if (i < 0 || i >= records.length) return const SizedBox.shrink();
                        final name = records[i].predictedApp;
                        final short = name.length > 7 ? name.substring(0, 7) : name;
                        final isCorrect = records[i].wasCorrect == true;
                        final isWrong = records[i].wasCorrect == false;
                        final labelColor = isCorrect
                            ? GlassConstants.neonGreen
                            : isWrong
                                ? GlassConstants.neonRed
                                : (isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted);

                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            short,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 9,
                              fontWeight: isCorrect || isWrong ? FontWeight.w700 : FontWeight.w500,
                              color: labelColor,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: math.max(1.0, (maxY / 4).floorToDouble()),
                      getTitlesWidget: (val, _) => Text(
                        '${val.toInt()}',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 9,
                          color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted,
                        ),
                      ),
                    ),
                  ),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  // 🟢 Green Line: Cumulative Correct Predictions
                  LineChartBarData(
                    spots: greenSpots,
                    isCurved: true,
                    curveSmoothness: 0.2,
                    color: GlassConstants.neonGreen,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      checkToShowDot: (spot, barData) => true,
                      getDotPainter: (spot, percent, barData, index) {
                        final isTouched = _touchedIndex == index;
                        final record = (index >= 0 && index < records.length) ? records[index] : null;
                        final isCorrect = record?.wasCorrect == true;

                        return FlDotCirclePainter(
                          radius: isTouched ? 6 : (isCorrect ? 4.5 : 3),
                          color: isCorrect ? GlassConstants.neonGreen : GlassConstants.neonGreen.withValues(alpha: 0.4),
                          strokeWidth: 2,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          GlassConstants.neonGreen.withValues(alpha: 0.18),
                          GlassConstants.neonGreen.withValues(alpha: 0.02),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),

                  // 🔴 Red Line: Cumulative Missed Predictions
                  LineChartBarData(
                    spots: redSpots,
                    isCurved: true,
                    curveSmoothness: 0.2,
                    color: GlassConstants.neonRed,
                    barWidth: 2.5,
                    isStrokeCapRound: true,
                    dashArray: [6, 4],
                    dotData: FlDotData(
                      show: true,
                      checkToShowDot: (spot, barData) => true,
                      getDotPainter: (spot, percent, barData, index) {
                        final isTouched = _touchedIndex == index;
                        final record = (index >= 0 && index < records.length) ? records[index] : null;
                        final isWrong = record?.wasCorrect == false;

                        return FlDotCirclePainter(
                          radius: isTouched ? 6 : (isWrong ? 4.5 : 2.5),
                          color: isWrong ? GlassConstants.neonRed : GlassConstants.neonRed.withValues(alpha: 0.3),
                          strokeWidth: 1.5,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
                  ),
                ],
              ),
              duration: Motion.of(context, Motion.chart),
              curve: Motion.ease,
            ),
            ),
          ),
          const SizedBox(height: 14),

          // ── Bottom verification rule footer ──────────────────
          Row(
            children: [
              const Icon(Icons.timer_outlined, size: 14, color: GlassConstants.neonCyan),
              const SizedBox(width: 6),
              const Text(
                '7-Min Auto Verification: If you open the predicted app within 7 minutes, it confirms Correct (Green).',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 10,
                  color: GlassConstants.neonCyan,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _empty(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF12151A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(
          color: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.insights_rounded, size: 48, color: GlassConstants.neonGreen),
          const SizedBox(height: 16),
          Text(
            'No Prediction Data Yet',
            style: theme.textTheme.headlineMedium?.copyWith(color: GlassConstants.neonGreen),
          ),
          const SizedBox(height: 8),
          Text(
            'Run inference to start tracking the 7-minute prediction accuracy graph.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(label, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: color, fontWeight: FontWeight.w600)),
    ],
  );
}

class _StatBubble extends StatelessWidget {
  final String label, value;
  final Color color;
  const _StatBubble(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: GlassConstants.smallRadius,
      border: Border.all(color: color.withValues(alpha: 0.25)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedNumber(
          value,
          duration: Motion.chart,
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 9,
            color: color.withValues(alpha: 0.8),
            letterSpacing: 0.5,
          ),
        ),
      ],
    ),
  );
}


/// Clips to the left [t] fraction of the width (the chart's draw-in).
class _RevealClipper extends CustomClipper<Rect> {
  final double t;
  const _RevealClipper(this.t);
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, -8, size.width * t, size.height + 16);
  @override
  bool shouldReclip(_RevealClipper old) => old.t != t;
}
