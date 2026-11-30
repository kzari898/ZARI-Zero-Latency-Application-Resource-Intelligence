// ============================================================
//  widgets/glass_card.dart
//  The one card surface: hairline border, layered soft shadow,
//  top-lit sheen in dark mode, lift on hover when tappable.
// ============================================================

import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';
import '../core/motion/motion.dart';
import 'page_layout.dart' show kCardPadding;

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
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: Motion.hoverIn,
      reverseDuration: Motion.hoverOut,
    );
    _elevation = Tween<double>(begin: 0, end: 1)
        .animate(CurvedAnimation(parent: _ctrl, curve: Motion.ease));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final radius  = widget.borderRadius ?? GlassConstants.defaultRadius;
    final canHover = widget.hoverable && widget.onTap != null;
    final isDark  = Theme.of(context).brightness == Brightness.dark;

    // Default card background: white in light mode, deep card in dark mode
    final defaultBg = isDark ? GlassConstants.darkCard : GlassConstants.cardBackground;
    final defaultBorder = isDark ? GlassConstants.darkBorder : GlassConstants.borderWeak;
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
        onTapDown:   widget.onTap != null ? (_) => setState(() => _pressed = true)  : null,
        onTapUp:     widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: widget.onTap != null ? ()  => setState(() => _pressed = false) : null,
        child: AnimatedScale(
          scale: _pressed ? 0.985 : 1,
          duration: Motion.of(context, Motion.press),
          child: AnimatedBuilder(
          animation: _elevation,
          builder: (_, __) {
            final lift = _elevation.value;
            return AnimatedContainer(
              duration: Motion.of(context, Motion.hoverIn),
              width: widget.width,
              height: widget.height,
              padding: widget.padding ?? kCardPadding,
              transform: Matrix4.translationValues(0, -lift * 2, 0),
              decoration: BoxDecoration(
                color: widget.backgroundColor ?? defaultBg,
                gradient: widget.backgroundColor == null ? GlassConstants.cardSheen(isDark) : null,
                borderRadius: radius,
                border: Border.all(
                  color: _hovered ? defaultBorderHover : (widget.borderColor ?? defaultBorder),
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
      ),
    );
  }
}
