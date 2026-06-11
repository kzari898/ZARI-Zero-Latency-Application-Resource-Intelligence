// ============================================================
//  core/theme/app_theme.dart
//  ZARI – Light + Dark Material 3 themes
//  Electric violet + sky cyan + mint teal
// ============================================================

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/glass_constants.dart';

abstract final class AppTheme {
  // ── Light palette ──────────────────────────────────────────
  static const Color _bg          = Color(0xFFF0F2FF);
  static const Color _surface     = Color(0xFFFFFFFF);
  static const Color _primary     = Color(0xFF6C47FF);
  static const Color _secondary   = Color(0xFF00C9FF);
  static const Color _tertiary    = Color(0xFF00D4A8);
  static const Color _danger      = Color(0xFFFF4567);
  static const Color _textPrimary = Color(0xFF1A1D3A);
  static const Color _textMuted   = Color(0xFF7B82A8);
  static const Color _border      = Color(0xFFE4E6F5);

  // ── Dark palette ───────────────────────────────────────────
  static const Color _darkBg      = Color(0xFF0D0E1A);
  static const Color _darkSurface = Color(0xFF14162A);
  static const Color _darkCard    = Color(0xFF1C1F3A);
  static const Color _darkBorder  = Color(0xFF2A2D4A);
  static const Color _darkText    = Color(0xFFE8EAFF);
  static const Color _darkMuted   = Color(0xFF6B6F9A);

  // ── Light Theme ────────────────────────────────────────────
  static ThemeData get lightTheme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: const ColorScheme.light(
      surface:                 _surface,
      primary:                 _primary,
      secondary:               _secondary,
      tertiary:                _tertiary,
      error:                   _danger,
      onSurface:               _textPrimary,
      onPrimary:               Colors.white,
      onSecondary:             Colors.white,
      surfaceContainerHighest: _bg,
      outline:                 _border,
    ),
    scaffoldBackgroundColor: _bg,
    fontFamily: GoogleFonts.spaceGrotesk().fontFamily,
    textTheme: TextTheme(
      displayLarge:   GoogleFonts.spaceGrotesk(fontSize: 57, fontWeight: FontWeight.w800, letterSpacing: -1.5, color: _textPrimary),
      displayMedium:  GoogleFonts.spaceGrotesk(fontSize: 45, fontWeight: FontWeight.w700, color: _textPrimary),
      headlineLarge:  GoogleFonts.spaceGrotesk(fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: 2, color: _textPrimary),
      headlineMedium: GoogleFonts.spaceGrotesk(fontSize: 24, fontWeight: FontWeight.w700, color: _textPrimary),
      headlineSmall:  GoogleFonts.spaceGrotesk(fontSize: 20, fontWeight: FontWeight.w700, color: _textPrimary),
      titleLarge:     GoogleFonts.spaceGrotesk(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: _textPrimary),
      bodyLarge:      GoogleFonts.spaceGrotesk(fontSize: 16, fontWeight: FontWeight.w400, color: _textPrimary),
      bodyMedium:     GoogleFonts.spaceGrotesk(fontSize: 14, fontWeight: FontWeight.w400, color: _textMuted),
      labelLarge:     GoogleFonts.jetBrainsMono(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: _primary),
      labelSmall:     GoogleFonts.jetBrainsMono(fontSize: 10, letterSpacing: 2, color: _textMuted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
      titleTextStyle: GoogleFonts.spaceGrotesk(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 3, color: _textPrimary),
    ),
    cardTheme: CardThemeData(
      color: _surface, elevation: 0, shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: GlassConstants.defaultRadius,
        side: const BorderSide(color: _border),
      ),
      margin: EdgeInsets.zero,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _primary, foregroundColor: Colors.white,
        textStyle: GoogleFonts.spaceGrotesk(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        elevation: 0, shadowColor: Colors.transparent,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _primary,
        side: const BorderSide(color: _primary, width: 1.5),
        textStyle: GoogleFonts.spaceGrotesk(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 1.2),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: _primary,
        textStyle: GoogleFonts.spaceGrotesk(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.5),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: GlassConstants.inputBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border:        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _primary, width: 2)),
      errorBorder:   OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _danger, width: 1.5)),
      labelStyle: GoogleFonts.spaceGrotesk(color: _textMuted, fontSize: 14),
      hintStyle:  GoogleFonts.spaceGrotesk(color: _textMuted, fontSize: 14),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? _primary : Colors.transparent),
      side: const BorderSide(color: _border, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    dividerTheme: const DividerThemeData(color: _border, thickness: 1, space: 1),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      selectedIconTheme:   const IconThemeData(color: _primary,   size: 22),
      unselectedIconTheme: const IconThemeData(color: _textMuted, size: 20),
      selectedLabelTextStyle:   GoogleFonts.spaceGrotesk(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: _primary),
      unselectedLabelTextStyle: GoogleFonts.spaceGrotesk(fontSize: 11, color: _textMuted),
      indicatorColor: const Color(0x206C47FF),
      useIndicator: true,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: _primary, linearTrackColor: _border),
  );

  // ── Dark Theme ─────────────────────────────────────────────
  static ThemeData get darkTheme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      surface:                 _darkSurface,
      primary:                 _primary,
      secondary:               _secondary,
      tertiary:                _tertiary,
      error:                   _danger,
      onSurface:               _darkText,
      onPrimary:               Colors.white,
      onSecondary:             Colors.white,
      surfaceContainerHighest: _darkCard,
      outline:                 _darkBorder,
    ),
    scaffoldBackgroundColor: _darkBg,
    fontFamily: GoogleFonts.spaceGrotesk().fontFamily,
    textTheme: TextTheme(
      displayLarge:   GoogleFonts.spaceGrotesk(fontSize: 57, fontWeight: FontWeight.w800, color: _darkText),
      displayMedium:  GoogleFonts.spaceGrotesk(fontSize: 45, fontWeight: FontWeight.w700, color: _darkText),
      headlineLarge:  GoogleFonts.spaceGrotesk(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: 2, color: _darkText),
      headlineMedium: GoogleFonts.spaceGrotesk(fontSize: 24, fontWeight: FontWeight.w700, color: _darkText),
      headlineSmall:  GoogleFonts.spaceGrotesk(fontSize: 20, fontWeight: FontWeight.w700, color: _darkText),
      titleLarge:     GoogleFonts.spaceGrotesk(fontSize: 18, fontWeight: FontWeight.w700, color: _darkText),
      bodyLarge:      GoogleFonts.spaceGrotesk(fontSize: 16, fontWeight: FontWeight.w500, color: _darkText),
      bodyMedium:     GoogleFonts.spaceGrotesk(fontSize: 14, fontWeight: FontWeight.w400, color: _darkMuted),
      labelLarge:     GoogleFonts.jetBrainsMono(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: _primary),
      labelSmall:     GoogleFonts.jetBrainsMono(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 2, color: _darkMuted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
      titleTextStyle: GoogleFonts.spaceGrotesk(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 3, color: _darkText),
    ),
    cardTheme: CardThemeData(
      color: _darkCard, elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: GlassConstants.defaultRadius,
        side: const BorderSide(color: _darkBorder),
      ),
      margin: EdgeInsets.zero,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _primary, foregroundColor: Colors.white,
        textStyle: GoogleFonts.spaceGrotesk(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _primary,
        side: const BorderSide(color: _primary, width: 1.5),
        textStyle: GoogleFonts.spaceGrotesk(fontSize: 14, fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: _primary,
        textStyle: GoogleFonts.spaceGrotesk(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: _darkCard,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border:        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _darkBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _darkBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _primary, width: 2)),
      errorBorder:   OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _danger, width: 1.5)),
      labelStyle: const TextStyle(color: _darkMuted),
      hintStyle:  const TextStyle(color: _darkMuted),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? _primary : Colors.transparent),
      side: const BorderSide(color: _darkBorder, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    dividerTheme: const DividerThemeData(color: _darkBorder, thickness: 1, space: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? _primary : _darkMuted),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? const Color(0x406C47FF) : _darkBorder),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.transparent,
      selectedIconTheme:   const IconThemeData(color: _primary,   size: 22),
      unselectedIconTheme: const IconThemeData(color: _darkMuted, size: 20),
      selectedLabelTextStyle:   GoogleFonts.spaceGrotesk(fontSize: 11, fontWeight: FontWeight.w700, color: _primary),
      unselectedLabelTextStyle: GoogleFonts.spaceGrotesk(fontSize: 11, color: _darkMuted),
      indicatorColor: const Color(0x206C47FF),
      useIndicator: true,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: _primary, linearTrackColor: _darkBorder),
  );
}