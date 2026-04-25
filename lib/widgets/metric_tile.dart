// ============================================================
//  widgets/metric_tile.dart
//  Compact stat tile: label + large value + optional trend.
// ============================================================

import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';
import 'glass_card.dart';

class MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String? unit;
  final Color? valueColor;
  final IconData? icon;
  final double? trendPercent;  // null = no trend
  final bool isHighlighted;

  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.valueColor,
    this.icon,
    this.trendPercent,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = valueColor ?? GlassConstants.neonCyan;

    return GlassCard(
      borderColor: isHighlighted ? accent.withValues(alpha: 0.5) : null,
      backgroundColor: isHighlighted
          ? accent.withValues(alpha: 0.08)
          : GlassConstants.cardBackground,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Label row
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: accent),
                const SizedBox(width: 6),
              ],
              Text(
                label.toUpperCase(),
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Value
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: theme.textTheme.headlineLarge?.copyWith(
                  color: accent,
                  fontFamily: 'JetBrainsMono',
                  fontSize: 28,
                  height: 1,
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    unit!,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ],
          ),

          // Trend
          if (trendPercent != null) ...[
            const SizedBox(height: 6),
            _TrendBadge(trendPercent: trendPercent!),
          ],
        ],
      ),
    );
  }
}

class _TrendBadge extends StatelessWidget {
  final double trendPercent;
  const _TrendBadge({required this.trendPercent});

  @override
  Widget build(BuildContext context) {
    final isUp    = trendPercent >= 0;
    final color   = isUp ? GlassConstants.neonGreen : GlassConstants.neonRed;
    final icon    = isUp ? Icons.trending_up_rounded
        : Icons.trending_down_rounded;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Text(
          '${trendPercent.abs().toStringAsFixed(1)}%',
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 11,
            color: color,
          ),
        ),
      ],
    );
  }
}