// ============================================================
//  widgets/glass_card.dart
//  Reusable glassmorphic container with blur + frosted effect.
// ============================================================

import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;
  final Color? borderColor;
  final double blurSigma;
  final Color? backgroundColor;
  final List<BoxShadow>? shadows;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.width,
    this.height,
    this.borderRadius,
    this.borderColor,
    this.blurSigma = GlassConstants.blurMedium,
    this.backgroundColor,
    this.shadows,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius  = borderRadius ?? GlassConstants.defaultRadius;
    final content = ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          width: width,
          height: height,
          padding: padding ?? const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: backgroundColor ?? GlassConstants.cardBackground,
            borderRadius: radius,
            border: Border.all(
              color: borderColor ?? GlassConstants.borderMedium,
              width: 1.0,
            ),
            boxShadow: shadows ?? GlassConstants.cardShadow,
          ),
          child: child,
        ),
      ),
    );

    if (onTap != null) {
      return GestureDetector(onTap: onTap, child: content);
    }
    return content;
  }
}
