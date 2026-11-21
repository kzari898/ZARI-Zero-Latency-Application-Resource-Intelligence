// ============================================================
//  core/constants/glass_constants.dart
//  ZARI – design tokens v3 ("Charcoal Ink" / "Alabaster")
//  Neutral grounds, one cobalt accent, status colours that mean
//  something (green ok, amber near limit, red over it).
//  Token names are legacy (neonViolet is now the cobalt accent);
//  kept so the 35 files that use them need no rename.
// ============================================================

import 'package:flutter/material.dart';

abstract final class GlassConstants {
  // ── Blur sigmas ────────────────────────────────────────────
  static const double blurStrong = 40.0;
  static const double blurMedium = 20.0;
  static const double blurLight  = 10.0;

  // ── Background fills ───────────────────────────────────────
  static const Color scaffoldBg      = Color(0xFFF4F5F7); // alabaster
  static const Color cardBackground  = Color(0xFFFFFFFF);
  static const Color inputBackground = Color(0xFFF7F8FA);
  static const Color modalBackground = Color(0xF2FFFFFF);
  static const Color overlayBarrier  = Color(0x80000000);

  // ── Border colours ─────────────────────────────────────────
  static const Color borderWeak    = Color(0xFFE4E6EA);
  static const Color borderMedium  = Color(0xFFD3D6DC);
  static const Color borderStrong  = Color(0xFFB6BBC4);
  static const Color borderPrimary = Color(0xFF2B72E0);
  static const Color borderDanger  = Color(0xFFE5484D);
  static const Color borderSuccess = Color(0xFF14A874);
  static const Color borderInfo    = Color(0xFF0EA5C6);

  // ── Tinted fills ───────────────────────────────────────────
  static const Color violetFill = Color(0xFFE7EFFC); // cobalt tint
  static const Color cyanFill   = Color(0xFFE3F5F9);
  static const Color greenFill  = Color(0xFFE2F5EC);
  static const Color redFill    = Color(0xFFFCEBEC);
  static const Color amberFill  = Color(0xFFFDF3E1);

  // ── Border radius (one scale: 8 / 12 / 16 / pill) ──────────
  static final BorderRadius defaultRadius = BorderRadius.circular(12);
  static final BorderRadius largeRadius   = BorderRadius.circular(16);
  static final BorderRadius smallRadius   = BorderRadius.circular(8);
  static final BorderRadius pillRadius    = BorderRadius.circular(100);

  // ── Accent and status colours ──────────────────────────────
  // Mid-luminance so one value reads on both the light and dark grounds.
  static const Color neonViolet = Color(0xFF2B72E0); // cobalt: primary accent
  static const Color neonCyan   = Color(0xFF0EA5C6); // info
  static const Color neonGreen  = Color(0xFF14A874); // ok
  static const Color neonAmber  = Color(0xFFE5940A); // near limit
  static const Color neonRed    = Color(0xFFE5484D); // over limit
  static const Color neonPink   = Color(0xFFD6608F); // rare secondary

  // ── Text colours ───────────────────────────────────────────
  static const Color textPrimary  = Color(0xFF16181D);
  static const Color textMuted    = Color(0xFF5E6673);
  static const Color textOnAccent = Color(0xFFFFFFFF);

  // ── Gradient presets (two close hues, never a rainbow) ─────
  static const LinearGradient cyanGradient = LinearGradient(
    colors: [Color(0xFF2B72E0), Color(0xFF0EA5C6)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient violetGradient = LinearGradient(
    colors: [Color(0xFF1F5FC4), Color(0xFF2B72E0)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient dangerGradient = LinearGradient(
    colors: [Color(0xFFE5484D), Color(0xFFE5940A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient preloadGradient = LinearGradient(
    colors: [Color(0xFF14A874), Color(0xFF0EA5C6)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sunriseGradient = LinearGradient(
    colors: [Color(0xFFE5940A), Color(0xFFE5484D)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // ── Shadows (neutral, short) ───────────────────────────────
  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> get accentShadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.10),
      blurRadius: 16,
      spreadRadius: -4,
      offset: const Offset(0, 6),
    ),
  ];

  static List<BoxShadow> get dangerShadow => [
    BoxShadow(
      color: neonRed.withValues(alpha: 0.18),
      blurRadius: 16,
      spreadRadius: -4,
    ),
  ];

  static List<BoxShadow> get successShadow => [
    BoxShadow(
      color: neonGreen.withValues(alpha: 0.18),
      blurRadius: 16,
      spreadRadius: -4,
    ),
  ];
}
