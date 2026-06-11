// ============================================================
//  core/constants/glass_constants.dart
//  ZARI – Light vibrant design tokens v2
//  Premium light theme: soft whites + vivid electric accents
// ============================================================

import 'package:flutter/material.dart';

abstract final class GlassConstants {
  // ── Blur sigmas ────────────────────────────────────────────
  static const double blurStrong = 40.0;
  static const double blurMedium = 20.0;
  static const double blurLight  = 10.0;

  // ── Background fills ───────────────────────────────────────
  static const Color scaffoldBg     = Color(0xFFF0F2FF); // lavender-white
  static const Color cardBackground = Color(0xFFFFFFFF); // pure white
  static const Color inputBackground = Color(0xFFF5F6FF);
  static const Color modalBackground = Color(0x99FFFFFF);
  static const Color overlayBarrier  = Color(0x66000000);

  // ── Border colours ─────────────────────────────────────────
  static const Color borderWeak    = Color(0xFFE4E6F5);
  static const Color borderMedium  = Color(0xFFCDD0EE);
  static const Color borderStrong  = Color(0xFFB0B5DF);
  static const Color borderPrimary = Color(0xFF6C47FF);   // violet
  static const Color borderDanger  = Color(0xFFFF4567);
  static const Color borderSuccess = Color(0xFF00D4A8);
  static const Color borderInfo    = Color(0xFF00C9FF);

  // ── Tinted fills ───────────────────────────────────────────
  static const Color violetFill = Color(0xFFEDE8FF); // soft violet tint
  static const Color cyanFill   = Color(0xFFE0F8FF); // soft sky tint
  static const Color greenFill  = Color(0xFFDFF9F3); // soft mint tint
  static const Color redFill    = Color(0xFFFFEAEE); // soft coral tint
  static const Color amberFill  = Color(0xFFFFF4E0); // soft amber tint

  // ── Border radius ──────────────────────────────────────────
  static final BorderRadius defaultRadius = BorderRadius.circular(16);
  static final BorderRadius largeRadius   = BorderRadius.circular(24);
  static final BorderRadius smallRadius   = BorderRadius.circular(10);
  static final BorderRadius pillRadius    = BorderRadius.circular(100);

  // ── Accent colours (vivid, eye-catching) ───────────────────
  static const Color neonCyan   = Color(0xFF00C9FF); // vivid sky
  static const Color neonGreen  = Color(0xFF00D4A8); // vivid mint
  static const Color neonViolet = Color(0xFF6C47FF); // electric violet
  static const Color neonRed    = Color(0xFFFF4567); // coral red
  static const Color neonAmber  = Color(0xFFFF9500); // vivid amber
  static const Color neonPink   = Color(0xFFFF4DAD); // hot pink

  // ── Text colours ───────────────────────────────────────────
  static const Color textPrimary = Color(0xFF1A1D3A); // deep navy
  static const Color textMuted   = Color(0xFF7B82A8); // lavender gray
  static const Color textOnAccent = Color(0xFFFFFFFF); // white on buttons

  // ── Gradient presets ───────────────────────────────────────
  static const LinearGradient cyanGradient = LinearGradient(
    colors: [Color(0xFF6C47FF), Color(0xFF00C9FF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient violetGradient = LinearGradient(
    colors: [Color(0xFF6C47FF), Color(0xFFFF4DAD)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient dangerGradient = LinearGradient(
    colors: [Color(0xFFFF4567), Color(0xFFFF9500)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient preloadGradient = LinearGradient(
    colors: [Color(0xFF00D4A8), Color(0xFF6C47FF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sunriseGradient = LinearGradient(
    colors: [Color(0xFFFF9500), Color(0xFFFF4DAD)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // ── Card shadow (light, coloured) ──────────────────────────
  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: const Color(0xFF6C47FF).withValues(alpha: 0.08),
      blurRadius: 24,
      spreadRadius: 0,
      offset: const Offset(0, 6),
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 8,
      offset: const Offset(0, 2),
    ),
  ];

  static List<BoxShadow> get accentShadow => [
    BoxShadow(
      color: const Color(0xFF6C47FF).withValues(alpha: 0.30),
      blurRadius: 20,
      spreadRadius: -2,
      offset: const Offset(0, 8),
    ),
  ];

  static List<BoxShadow> get dangerShadow => [
    BoxShadow(
      color: const Color(0xFFFF4567).withValues(alpha: 0.25),
      blurRadius: 20,
      spreadRadius: -2,
    ),
  ];

  static List<BoxShadow> get successShadow => [
    BoxShadow(
      color: const Color(0xFF00D4A8).withValues(alpha: 0.25),
      blurRadius: 20,
      spreadRadius: -2,
    ),
  ];
}