// ============================================================
//  core/theme/app_theme.dart
//  Global Material ThemeData – Z.A.R.I. dark glassmorphic look
// ============================================================

import 'package:flutter/material.dart';
import '../constants/glass_constants.dart';

abstract final class AppTheme {
  // ── Color palette ─────────────────────────────────────────
  static const Color _bg          = Color(0xFF06070F);   // near-black deep space
  static const Color _surface     = Color(0xFF0D0E1A);
  static const Color _primary     = Color(0xFF00FFD1);   // neon cyan
  static const Color _secondary   = Color(0xFF7B61FF);   // electric violet
  static const Color _tertiary    = Color(0xFF39FF14);   // neon green – "pre-load"
  static const Color _danger      = Color(0xFFFF3B5C);   // safety-protocol red
  static const Color _warning     = Color(0xFFFFAB00);   // amber – kept for future use
  static const Color _textPrimary = Color(0xFFE8EAFF);
  static const Color _textMuted   = Color(0xFF6B6F9A);
  static const Color _border      = Color(0x33FFFFFF);   // 20 % white

  static ThemeData get darkTheme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,

    colorScheme: const ColorScheme.dark(
      surface:          _bg,
      primary:          _primary,
      secondary:        _secondary,
      tertiary:         _tertiary,
      error:            _danger,
      onSurface:        _textPrimary,
      onPrimary:        _bg,
      onSecondary:      _textPrimary,
      surfaceContainerHighest: _surface,
    ),

    scaffoldBackgroundColor: _bg,

    // ── Typography (Rajdhani display + JetBrains Mono code) ──
    fontFamily: 'Rajdhani',
    textTheme: const TextTheme(
      displayLarge: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 57,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.5,
        color: _textPrimary,
      ),
      displayMedium: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 45,
        fontWeight: FontWeight.w600,
        color: _textPrimary,
      ),
      headlineLarge: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: 2,
        color: _textPrimary,
      ),
      headlineMedium: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 24,
        fontWeight: FontWeight.w600,
        color: _textPrimary,
      ),
      titleLarge: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: 1,
        color: _textPrimary,
      ),
      bodyLarge: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: _textPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 14,
        color: _textMuted,
      ),
      labelLarge: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.5,
        color: _primary,
      ),
      labelSmall: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 10,
        letterSpacing: 2,
        color: _textMuted,
      ),
    ),

    // ── AppBar ─────────────────────────────────────────────
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: 3,
        color: _textPrimary,
      ),
    ),

    // ── Cards ──────────────────────────────────────────────
    cardTheme: CardThemeData(
      color: GlassConstants.cardBackground,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: GlassConstants.defaultRadius,
        side: const BorderSide(color: _border, width: 1),
      ),
      margin: EdgeInsets.zero,
    ),

    // ── Buttons ────────────────────────────────────────────
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _primary,
        foregroundColor: _bg,
        textStyle: const TextStyle(
          fontFamily: 'Rajdhani',
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 2,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _primary,
        side: const BorderSide(color: _primary, width: 1.5),
        textStyle: const TextStyle(
          fontFamily: 'Rajdhani',
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.5,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    ),

    // ── Input fields ───────────────────────────────────────
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: GlassConstants.inputBackground,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: _primary, width: 1.5),
      ),
      labelStyle: const TextStyle(color: _textMuted, fontFamily: 'Rajdhani'),
      hintStyle: const TextStyle(color: _textMuted, fontFamily: 'Rajdhani'),
    ),

    // ── Divider ────────────────────────────────────────────
    dividerTheme: const DividerThemeData(
      color: _border,
      thickness: 1,
      space: 1,
    ),

    // ── NavigationRail ─────────────────────────────────────
    navigationRailTheme: const NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      selectedIconTheme: IconThemeData(color: _primary, size: 22),
      unselectedIconTheme: IconThemeData(color: _textMuted, size: 20),
      selectedLabelTextStyle: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        color: _primary,
      ),
      unselectedLabelTextStyle: TextStyle(
        fontFamily: 'Rajdhani',
        fontSize: 11,
        color: _textMuted,
      ),
      indicatorColor: Color(0x2200FFD1),
      useIndicator: true,
    ),
  );
}