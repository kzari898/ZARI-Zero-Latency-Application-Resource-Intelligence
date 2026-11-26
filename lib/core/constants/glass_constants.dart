// ============================================================
//  core/constants/glass_constants.dart
//  ZARI – design tokens v4 (taste-skill deal: "Candy on black")
//  True-black ground, one aqua/teal accent, status colours that mean
//  something (green ok, amber near limit, red over it).
//  Token names are legacy (neonViolet is now the teal accent);
//  kept so the 35 files that use them need no rename.
// ============================================================

import 'package:flutter/material.dart';

abstract final class GlassConstants {
  // ── Blur sigmas ────────────────────────────────────────────
  static const double blurStrong = 40.0;
  static const double blurMedium = 20.0;
  static const double blurLight  = 10.0;

  // ── Background fills ───────────────────────────────────────
  static const Color scaffoldBg      = Color(0xFFF5F5F4); // paper
  static const Color cardBackground  = Color(0xFFFFFFFF);
  static const Color inputBackground = Color(0xFFF7F8FA);
  static const Color modalBackground = Color(0xF2FFFFFF);
  static const Color overlayBarrier  = Color(0x80000000);

  // ── Border colours ─────────────────────────────────────────
  static const Color borderWeak    = Color(0xFFE7E8EC);
  static const Color borderMedium  = Color(0xFFD3D6DC);
  static const Color borderStrong  = Color(0xFFB6BBC4);
  static const Color borderPrimary = Color(0xFF14A3AE);
  static const Color borderDanger  = Color(0xFFE5484D);
  static const Color borderSuccess = Color(0xFF14A874);
  static const Color borderInfo    = Color(0xFF3B82F6);

  // ── Tinted fills ───────────────────────────────────────────
  static const Color violetFill = Color(0xFFE1F6F7); // teal tint
  static const Color cyanFill   = Color(0xFFE6EFFE);
  static const Color greenFill  = Color(0xFFE2F5EC);
  static const Color redFill    = Color(0xFFFCEBEC);
  static const Color amberFill  = Color(0xFFFDF3E1);

  // ── Border radius (one scale: 12 / 16 / 22 / pill) ─────────
  static final BorderRadius defaultRadius = BorderRadius.circular(16);
  static final BorderRadius largeRadius   = BorderRadius.circular(22);
  static final BorderRadius smallRadius   = BorderRadius.circular(12);
  static final BorderRadius pillRadius    = BorderRadius.circular(100);

  // ── Accent and status colours ──────────────────────────────
  // Mid-luminance so one value reads on both the light and dark grounds.
  static const Color neonViolet = Color(0xFF14A3AE); // teal: primary accent (aqua #93F1F7 on black)
  static const Color neonCyan   = Color(0xFF3B82F6); // info (blue, apart from the teal accent)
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
    colors: [Color(0xFF14A3AE), Color(0xFF3B82F6)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient violetGradient = LinearGradient(
    colors: [Color(0xFF0E8A93), Color(0xFF14A3AE)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient dangerGradient = LinearGradient(
    colors: [Color(0xFFE5484D), Color(0xFFE5940A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient preloadGradient = LinearGradient(
    colors: [Color(0xFF14A874), Color(0xFF14A3AE)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sunriseGradient = LinearGradient(
    colors: [Color(0xFFE5940A), Color(0xFFE5484D)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // ── Shadows (neutral, layered: a contact line + a soft ambient) ──
  static List<BoxShadow> get cardShadow => [
    BoxShadow(color: Colors.black.withValues(alpha: 0.035), blurRadius: 2, offset: const Offset(0, 1)),
    BoxShadow(color: Colors.black.withValues(alpha: 0.045), blurRadius: 18, spreadRadius: -6, offset: const Offset(0, 6)),
  ];

  static List<BoxShadow> get accentShadow => [
    BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 3, offset: const Offset(0, 1)),
    BoxShadow(color: Colors.black.withValues(alpha: 0.11), blurRadius: 32, spreadRadius: -10, offset: const Offset(0, 14)),
  ];

  // ── Card surface ───────────────────────────────────────────
  static const Color darkCard   = Color(0xFF0D0D0D);
  static const Color darkBorder = Color(0xFF222222);

  /// Dark cards are lit from the top (a faint sheen); light cards stay flat white.
  static Gradient? cardSheen(bool isDark) => isDark
      ? const LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color(0xFF151515), darkCard],
        )
      : null;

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
