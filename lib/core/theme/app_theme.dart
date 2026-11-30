// ============================================================
//  core/theme/app_theme.dart
//  ZARI – Light + Dark Material 3 themes
//  Dealt by taste-skill for a software page: palette "Candy on black"
//  (#000 ground, #0d0d0d surface, aqua #93F1F7 accent), type Urbanist
//  (display 500-600, tight tracking) with DM Mono for figures.
//  Light mode keeps the same system on paper with a deeper teal.
// ============================================================

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/glass_constants.dart';

class _Palette {
  final Color bg, surface, card, border, text, muted, primary, input;
  const _Palette({
    required this.bg, required this.surface, required this.card,
    required this.border, required this.text, required this.muted,
    required this.primary, required this.input,
  });
}

abstract final class AppTheme {
  static const _light = _Palette(
    bg:      GlassConstants.scaffoldBg,
    surface: Color(0xFFFFFFFF),
    card:    Color(0xFFFFFFFF),
    border:  GlassConstants.borderWeak,
    text:    GlassConstants.textPrimary,
    muted:   GlassConstants.textMuted,
    primary: Color(0xFF0B8C96), // teal, 4.6:1 on white
    input:   GlassConstants.inputBackground,
  );

  static const _dark = _Palette(
    bg:      Color(0xFF000000),
    surface: Color(0xFF0D0D0D),
    card:    Color(0xFF0D0D0D),
    border:  Color(0xFF222222),
    text:    Color(0xFFFFFFFF),
    muted:   Color(0xFF9C9C9C),
    primary: Color(0xFF93F1F7), // dealt aqua: 15:1 on black
    input:   Color(0xFF151515),
  );

  static ThemeData get lightTheme => _build(Brightness.light, _light);
  static ThemeData get darkTheme  => _build(Brightness.dark,  _dark);

  static ThemeData _build(Brightness b, _Palette p) {
    final isDark = b == Brightness.dark;
    final base = ColorScheme.fromSeed(seedColor: p.primary, brightness: b);
    final scheme = base.copyWith(
      surface:                 p.surface,
      primary:                 p.primary,
      onPrimary:               isDark ? Colors.black : Colors.white,
      secondary:               GlassConstants.neonCyan,
      onSecondary:             Colors.white,
      tertiary:                GlassConstants.neonGreen,
      error:                   GlassConstants.neonRed,
      onSurface:               p.text,
      onSurfaceVariant:        p.muted,
      surfaceContainerHighest: p.card,
      outline:                 p.border,
      outlineVariant:          p.border,
    );

    TextStyle head(double size, FontWeight w, [double ls = 0]) =>
        GoogleFonts.urbanist(fontSize: size, fontWeight: w, letterSpacing: ls, color: p.text, height: 1.1);
    TextStyle body(double size, FontWeight w, Color c) =>
        GoogleFonts.urbanist(fontSize: size, fontWeight: w, color: c, height: 1.45);
    // Small eyebrow labels, tracked out, muted.
    TextStyle label(double size, Color c, [FontWeight w = FontWeight.w600]) =>
        GoogleFonts.urbanist(fontSize: size, fontWeight: w, letterSpacing: 0.6, color: c, height: 1.3);

    final radius = BorderRadius.circular(12);
    OutlineInputBorder field(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c, width: w));

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      fontFamily: GoogleFonts.urbanist().fontFamily,
      textTheme: TextTheme(
        displayLarge:   head(56, FontWeight.w600, -2.2),
        displayMedium:  head(42, FontWeight.w600, -1.6),
        headlineLarge:  head(32, FontWeight.w600, -1.1),
        headlineMedium: head(24, FontWeight.w600, -0.7),
        headlineSmall:  head(20, FontWeight.w600, -0.4),
        titleLarge:     body(18, FontWeight.w600, p.text),
        titleMedium:    body(16, FontWeight.w600, p.text),
        titleSmall:     body(14, FontWeight.w600, p.text),
        bodyLarge:      body(16, FontWeight.w500, p.text),
        bodyMedium:     body(14.5, FontWeight.w500, p.muted),
        bodySmall:      body(12.5, FontWeight.w500, p.muted),
        labelLarge:     label(12.5, p.primary),
        labelMedium:    label(12, p.muted),
        labelSmall:     label(11, p.muted),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
        foregroundColor: p.text,
        titleTextStyle: head(20, FontWeight.w600, -0.4),
      ),
      cardTheme: CardThemeData(
        color: p.card, elevation: 0, shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: GlassConstants.defaultRadius,
          side: BorderSide(color: p.border),
        ),
        margin: EdgeInsets.zero,
      ),
      // Buttons: one solid + one outline pair, same height, press darkens.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primary, foregroundColor: scheme.onPrimary,
          textStyle: body(14, FontWeight.w600, scheme.onPrimary),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: radius),
          elevation: 0, shadowColor: Colors.transparent,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary, foregroundColor: scheme.onPrimary,
          textStyle: body(14, FontWeight.w600, scheme.onPrimary),
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          side: BorderSide(color: isDark ? const Color(0xFF2E2E2E) : GlassConstants.borderMedium),
          textStyle: body(14, FontWeight.w600, p.text),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primary,
          textStyle: body(13, FontWeight.w600, p.primary),
          // Compact: a link in a card header must not make the row taller than its title.
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: p.input,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border:             field(p.border),
        enabledBorder:      field(p.border),
        focusedBorder:      field(p.primary, 2),
        errorBorder:        field(GlassConstants.neonRed, 1.5),
        focusedErrorBorder: field(GlassConstants.neonRed, 2),
        labelStyle: body(14, FontWeight.w400, p.muted),
        hintStyle:  body(14, FontWeight.w400, p.muted),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.primary : Colors.transparent),
        side: BorderSide(color: p.muted, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : p.muted),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.primary : p.border),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFFF2F2F2) : const Color(0xFF16181D),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: body(12, FontWeight.w500, isDark ? const Color(0xFF16181D) : Colors.white),
        waitDuration: const Duration(milliseconds: 400),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : const Color(0xFF16181D),
        contentTextStyle: body(13, FontWeight.w500, Colors.white),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(borderRadius: GlassConstants.largeRadius, side: BorderSide(color: p.border)),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        selectedIconTheme:   IconThemeData(color: p.primary, size: 22),
        unselectedIconTheme: IconThemeData(color: p.muted,   size: 20),
        selectedLabelTextStyle:   body(11, FontWeight.w600, p.primary),
        unselectedLabelTextStyle: body(11, FontWeight.w500, p.muted),
        indicatorColor: p.primary.withValues(alpha: 0.12),
        useIndicator: true,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.primary, linearTrackColor: p.border),
    );
  }
}
