// ============================================================
//  widgets/glass_card.dart
//  Premium light card – white surface, coloured shadow,
//  subtle border, optional hover lift animation.
// ============================================================

import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';

class GlassCard extends StatefulWidget {
  final Widget                child;
  final EdgeInsetsGeometry?   padding;
  final double?               width;
  final double?               height;
  final BorderRadius?         borderRadius;
  final Color?                borderColor;
  final Color?                backgroundColor;
  final List<BoxShadow>?      shadows;
  final VoidCallback?         onTap;
  final bool                  hoverable;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.width,
    this.height,
    this.borderRadius,
    this.borderColor,
    this.backgroundColor,
    this.shadows,
    this.onTap,
    this.hoverable = true,
    // Kept for API compat – ignored in light theme
    double blurSigma = 20,
  });

  @override
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double>   _elevation;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _elevation = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final radius  = widget.borderRadius ?? GlassConstants.defaultRadius;
    final canHover = widget.hoverable && widget.onTap != null;
    final isDark  = Theme.of(context).brightness == Brightness.dark;

    // Default card background: white in light mode, deep card in dark mode
    final defaultBg = isDark ? const Color(0xFF1C1F3A) : GlassConstants.cardBackground;
    final defaultBorder = isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak;
    final defaultBorderHover = isDark
        ? (widget.borderColor ?? GlassConstants.borderPrimary).withValues(alpha: 0.6)
        : (widget.borderColor ?? GlassConstants.borderPrimary).withValues(alpha: 0.4);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: canHover ? (_) { setState(() => _hovered = true);  _ctrl.forward(); } : null,
      onExit:  canHover ? (_) { setState(() => _hovered = false); _ctrl.reverse(); } : null,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _elevation,
          builder: (_, __) {
            final lift = _elevation.value;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: widget.width,
              height: widget.height,
              padding: widget.padding ?? const EdgeInsets.all(20),
              transform: Matrix4.translationValues(0, -lift * 3, 0),
              decoration: BoxDecoration(
                color: widget.backgroundColor ?? defaultBg,
                borderRadius: radius,
                border: Border.all(
                  color: _hovered ? defaultBorderHover : (widget.borderColor ?? defaultBorder),
                  width: 1.5,
                ),
                boxShadow: widget.shadows ??
                    (canHover && _hovered
                        ? GlassConstants.accentShadow
                        : GlassConstants.cardShadow),
              ),
              child: widget.child,
            );
          },
        ),
      ),
    );
  }
}
