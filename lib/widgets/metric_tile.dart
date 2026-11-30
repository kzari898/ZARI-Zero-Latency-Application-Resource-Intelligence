// ============================================================
//  widgets/metric_tile.dart  –  v3
//  Stat card: quiet label, large neutral figure (colour only
//  when the caller passes a status colour), unit, subtitle.
// ============================================================

import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';
import '../core/motion/motion.dart';

class MetricTile extends StatefulWidget {
  final String   label;
  final String   value;
  final String?  unit;
  final String?  subtitle;
  final Color?   valueColor;
  final IconData? icon;
  final double?  trendPercent;
  final bool     isHighlighted;
  final VoidCallback? onTap;

  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.subtitle,
    this.valueColor,
    this.icon,
    this.trendPercent,
    this.isHighlighted = false,
    this.onTap,
  });

  @override
  State<MetricTile> createState() => _MetricTileState();
}

class _MetricTileState extends State<MetricTile>
    with SingleTickerProviderStateMixin {
  bool _hovered = false;
  bool _pressed = false;
  late AnimationController _ctrl;
  late Animation<double> _lift;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: Motion.hoverIn, reverseDuration: Motion.hoverOut);
    _lift = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Motion.ease));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = widget.valueColor ?? GlassConstants.neonViolet;
    final muted  = theme.colorScheme.onSurfaceVariant;

    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) { setState(() => _hovered = true);  _ctrl.forward(); },
      onExit:  (_) { setState(() => _hovered = false); _ctrl.reverse(); },
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown:   widget.onTap != null ? (_) => setState(() => _pressed = true)  : null,
        onTapUp:     widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: widget.onTap != null ? ()  => setState(() => _pressed = false) : null,
        child: AnimatedScale(
          scale: _pressed ? 0.985 : 1,
          duration: Motion.of(context, Motion.press),
          child: AnimatedBuilder(
          animation: _lift,
          builder: (_, __) => AnimatedContainer(
            duration: Motion.of(context, Motion.panel),
            // Only a tappable tile lifts; a static one just answers with its border.
            transform: Matrix4.translationValues(0, widget.onTap != null ? -_lift.value * 2 : 0, 0),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(
              color: widget.isHighlighted
                  ? Color.alphaBlend(accent.withValues(alpha: 0.07), isDark ? GlassConstants.darkCard : Colors.white)
                  : (isDark ? GlassConstants.darkCard : Colors.white),
              gradient: widget.isHighlighted ? null : GlassConstants.cardSheen(isDark),
              borderRadius: GlassConstants.defaultRadius,
              border: Border.all(
                color: _hovered || widget.isHighlighted
                    ? accent.withValues(alpha: 0.40)
                    : (isDark ? GlassConstants.darkBorder : GlassConstants.borderWeak),
              ),
              boxShadow: _hovered && widget.onTap != null
                  ? GlassConstants.accentShadow
                  : GlassConstants.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Icon + Label
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12.5, fontWeight: FontWeight.w500, color: muted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(widget.icon ?? Icons.bar_chart_rounded, size: 16,
                        color: widget.valueColor ?? muted.withValues(alpha: 0.7)),
                  ],
                ),
                const SizedBox(height: 14),

                // Value + Unit
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AnimatedNumber(
                      widget.value,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.9,
                        color: widget.valueColor ?? theme.colorScheme.onSurface,
                        height: 1.0,
                      ),
                    ),
                    if (widget.unit != null) ...[
                      const SizedBox(width: 4),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          widget.unit!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: muted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),

                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    widget.subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: muted,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],

                if (widget.trendPercent != null) ...[
                  const SizedBox(height: 8),
                  _TrendBadge(pct: widget.trendPercent!),
                ],
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }
}

class _TrendBadge extends StatelessWidget {
  final double pct;
  const _TrendBadge({required this.pct});
  @override
  Widget build(BuildContext context) {
    final up    = pct >= 0;
    final color = up ? GlassConstants.neonGreen : GlassConstants.neonRed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: GlassConstants.pillRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(up ? Icons.trending_up_rounded : Icons.trending_down_rounded,
              size: 12, color: color),
          const SizedBox(width: 4),
          Text('${pct.abs().toStringAsFixed(1)}%',
              style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}