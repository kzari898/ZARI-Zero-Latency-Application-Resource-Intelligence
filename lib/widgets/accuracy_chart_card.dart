// lib/widgets/accuracy_chart_card.dart
// Interactive prediction accuracy bar chart using fl_chart.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';
import '../services/app_prefs_service.dart';

class AccuracyChartCard extends StatefulWidget {
  final List<InferenceRecord> records;
  const AccuracyChartCard({super.key, required this.records});
  @override
  State<AccuracyChartCard> createState() => _AccuracyChartCardState();
}

class _AccuracyChartCardState extends State<AccuracyChartCard> {
  int? _touchedIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final records = widget.records.take(10).toList().reversed.toList();

    if (records.isEmpty) {
      return _empty(theme, isDark);
    }

    // Stats
    final withFeedback = records.where((r) => r.wasCorrect != null).toList();
    final correct   = withFeedback.where((r) => r.wasCorrect == true).length;
    final incorrect = withFeedback.where((r) => r.wasCorrect == false).length;
    final accuracy  = withFeedback.isEmpty ? 0.0 : correct / withFeedback.length;
    final avgConf   = records.isEmpty ? 0.0
        : records.map((r) => r.confidence).reduce((a, b) => a + b) / records.length;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14162A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(
          color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
          width: 1.5,
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: GlassConstants.neonViolet.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.bar_chart_rounded, color: GlassConstants.neonViolet, size: 18),
            ),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('PREDICTION ACCURACY', style: theme.textTheme.labelSmall),
              Text('Last ${records.length} predictions', style: theme.textTheme.bodyMedium?.copyWith(fontSize: 11)),
            ]),
            const Spacer(),
            // Legend
            _LegendDot(color: GlassConstants.neonGreen, label: '≥85%'),
            const SizedBox(width: 12),
            _LegendDot(color: GlassConstants.neonAmber, label: '70–85%'),
            const SizedBox(width: 12),
            _LegendDot(color: GlassConstants.neonRed, label: '<70%'),
          ]),
          const SizedBox(height: 20),

          // Summary stats
          Row(children: [
            _StatBubble('ACCURACY', withFeedback.isEmpty ? 'N/A' : '${(accuracy * 100).toStringAsFixed(0)}%', GlassConstants.neonGreen),
            const SizedBox(width: 12),
            _StatBubble('CORRECT', '$correct', GlassConstants.neonGreen),
            const SizedBox(width: 12),
            _StatBubble('WRONG', '$incorrect', GlassConstants.neonRed),
            const SizedBox(width: 12),
            _StatBubble('AVG CONF', '${(avgConf * 100).toStringAsFixed(0)}%', GlassConstants.neonViolet),
          ]),
          const SizedBox(height: 24),

          // Bar chart
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => const Color(0xFF1C1F3A),
                    getTooltipItem: (group, gi, rod, ri) {
                      final r = records[group.x];
                      final conf = (r.confidence * 100).toStringAsFixed(1);
                      final fb = r.wasCorrect == null ? '?' : (r.wasCorrect! ? '✓' : '✗');
                      return BarTooltipItem(
                        '${r.predictedApp}\n$conf%  $fb',
                        const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: Colors.white),
                      );
                    },
                  ),
                  touchCallback: (event, response) {
                    setState(() {
                      _touchedIndex = response?.spot?.touchedBarGroupIndex;
                    });
                  },
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (val, meta) {
                        final i = val.toInt();
                        if (i < 0 || i >= records.length) return const SizedBox.shrink();
                        final name = records[i].predictedApp;
                        final short = name.length > 6 ? name.substring(0, 6) : name;
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(short,
                            style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9, color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
                            textAlign: TextAlign.center,
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (val, meta) => Text(
                        '${val.toInt()}%',
                        style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9, color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
                      ),
                    ),
                  ),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 25,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                maxY: 100,
                barGroups: List.generate(records.length, (i) {
                  final r = records[i];
                  final pct = r.confidence * 100;
                  final isTouched = _touchedIndex == i;
                  Color barColor;
                  if (pct >= 85) {
                    barColor = GlassConstants.neonGreen;
                  } else if (pct >= 70) {
                    barColor = GlassConstants.neonAmber;
                  } else {
                    barColor = GlassConstants.neonRed;
                  }

                  // Overlay correct/wrong indicator
                  Color? overlayColor;
                  if (r.wasCorrect == true) {
                    overlayColor = GlassConstants.neonGreen;
                  } else if (r.wasCorrect == false) {
                    overlayColor = GlassConstants.neonRed;
                  }

                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: pct,
                        width: isTouched ? 22 : 18,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        gradient: LinearGradient(
                          colors: [barColor.withValues(alpha: 0.7), barColor],
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: 100,
                          color: barColor.withValues(alpha: 0.06),
                        ),
                        rodStackItems: overlayColor != null ? [
                          BarChartRodStackItem(pct - 4, pct, overlayColor.withValues(alpha: 0.6)),
                        ] : [],
                      ),
                    ],
                    showingTooltipIndicators: isTouched ? [0] : [],
                  );
                }),
              ),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
            ),
          ),
          const SizedBox(height: 12),
          // 85% threshold note
          Row(children: [
            Container(width: 20, height: 2,
              decoration: BoxDecoration(
                color: GlassConstants.neonAmber,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
            const SizedBox(width: 6),
            const Text('85% pre-load threshold',
              style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9, color: GlassConstants.neonAmber)),
            const Spacer(),
            if (withFeedback.isEmpty)
              Text('Rate predictions on the Inference screen',
                style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9, color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted)),
          ]),
        ],
      ),
    );
  }

  Widget _empty(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14162A) : Colors.white,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(
          color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
          width: 1.5,
        ),
        boxShadow: GlassConstants.cardShadow,
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.bar_chart_rounded, size: 48, color: GlassConstants.neonViolet),
        const SizedBox(height: 16),
        Text('No Predictions Yet', style: theme.textTheme.headlineMedium?.copyWith(color: GlassConstants.neonViolet)),
        const SizedBox(height: 8),
        Text('Run inference to see your accuracy graph here.', style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
      ]),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
    const SizedBox(width: 4),
    Text(label, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9, color: color)),
  ]);
}

class _StatBubble extends StatelessWidget {
  final String label, value;
  final Color color;
  const _StatBubble(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      borderRadius: GlassConstants.smallRadius,
      border: Border.all(color: color.withValues(alpha: 0.25)),
    ),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Text(value, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 18, fontWeight: FontWeight.w800, color: color)),
      const SizedBox(height: 2),
      Text(label, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 8, color: color.withValues(alpha: 0.7), letterSpacing: 0.5)),
    ]),
  );
}
