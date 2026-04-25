// ============================================================
//  core/theme/glass_constants.dart
//  Glassmorphism design tokens – colours, blur, radius, etc.
// ============================================================

import 'package:flutter/material.dart';

abstract final class GlassConstants {
  // ── Blur sigmas ────────────────────────────────────────────
  static const double blurStrong  = 40.0;
  static const double blurMedium  = 20.0;
  static const double blurLight   = 10.0;

  // ── Background fills ───────────────────────────────────────
  static const Color cardBackground   = Color(0x1AFFFFFF);  // 10 %
  static const Color inputBackground  = Color(0x0DFFFFFF);  // 5 %
  static const Color modalBackground  = Color(0x26000000);  // 15 %
  static const Color overlayBarrier   = Color(0xCC000000);  // 80 %

  // ── Border colours ─────────────────────────────────────────
  static const Color borderWeak      = Color(0x1AFFFFFF);   // 10 %
  static const Color borderMedium    = Color(0x33FFFFFF);   // 20 %
  static const Color borderStrong    = Color(0x66FFFFFF);   // 40 %
  static const Color borderPrimary   = Color(0x9900FFD1);   // cyan 60 %
  static const Color borderDanger    = Color(0x99FF3B5C);   // red  60 %
  static const Color borderSuccess   = Color(0x9939FF14);   // green60 %

  // ── Tinted fills ───────────────────────────────────────────
  static const Color cyanFill   = Color(0x1A00FFD1);
  static const Color violetFill = Color(0x1A7B61FF);
  static const Color greenFill  = Color(0x1A39FF14);
  static const Color redFill    = Color(0x1AFF3B5C);

  // ── Border radius ──────────────────────────────────────────
  static final BorderRadius defaultRadius  = BorderRadius.circular(16);
  static final BorderRadius largeRadius    = BorderRadius.circular(24);
  static final BorderRadius smallRadius    = BorderRadius.circular(8);
  static final BorderRadius pillRadius     = BorderRadius.circular(100);

  // ── Accent colours (raw) ───────────────────────────────────
  static const Color neonCyan    = Color(0xFF00FFD1);
  static const Color neonGreen   = Color(0xFF39FF14);
  static const Color neonViolet  = Color(0xFF7B61FF);
  static const Color neonRed     = Color(0xFFFF3B5C);
  static const Color neonAmber   = Color(0xFFFFAB00);

  // ── Gradient presets ───────────────────────────────────────
  static const LinearGradient cyanGradient = LinearGradient(
    colors: [Color(0xFF00FFD1), Color(0xFF7B61FF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient dangerGradient = LinearGradient(
    colors: [Color(0xFFFF3B5C), Color(0xFFFFAB00)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient preloadGradient = LinearGradient(
    colors: [Color(0xFF39FF14), Color(0xFF00FFD1)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // ── Shadow ─────────────────────────────────────────────────
  static List<BoxShadow> get cardShadow => [
    const BoxShadow(
      color: Color(0x3300FFD1),
      blurRadius: 24,
      spreadRadius: -4,
      offset: Offset(0, 8),
    ),
  ];

  static List<BoxShadow> get dangerShadow => [
    const BoxShadow(
      color: Color(0x55FF3B5C),
      blurRadius: 24,
      spreadRadius: -4,
    ),
  ];
}