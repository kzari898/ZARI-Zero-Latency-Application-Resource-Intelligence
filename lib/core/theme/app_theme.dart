// ============================================================
//  core/theme/app_theme.dart
//  ZARI – Light + Dark Material 3 themes
//  Alabaster (light) / Charcoal Ink (dark) grounds, cobalt accent.
//  Space Grotesk headings, Inter text, JetBrains Mono for data.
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
    primary: GlassConstants.neonViolet,
    input:   GlassConstants.inputBackground,
  );

  static const _dark = _Palette(
    bg:      Color(0xFF0B0D10),
    surface: Color(0xFF12151A),
    card:    Color(0xFF12151A),
    border:  Color(0xFF262B33),
    text:    Color(0xFFE6E8EB),
    muted:   Color(0xFF8A929E),
    primary: Color(0xFF5B9BF0), // lighter cobalt: 6.8:1 on the dark card
    input:   Color(0xFF171B21),
  );

  static ThemeData get lightTheme => _build(Brightness.light, _light);
  static ThemeData get darkTheme  => _build(Brightness.dark,  _dark);

  static ThemeData _build(Brightness b, _Palette p) {
    final isDark = b == Brightness.dark;
    final base = ColorScheme.fromSeed(seedColor: p.primary, brightness: b);
    final scheme = base.copyWith(
      surface:                 p.surface,
      primary:                 p.primary,
      onPrimary:               isDark ? const Color(0xFF0B0D10) : Colors.white,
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
        GoogleFonts.spaceGrotesk(fontSize: size, fontWeight: w, letterSpacing: ls, color: p.text, height: 1.15);
    TextStyle body(double size, FontWeight w, Color c) =>
        GoogleFonts.inter(fontSize: size, fontWeight: w, color: c, height: 1.45);

    final radius = BorderRadius.circular(8);
    OutlineInputBorder field(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: c, width: w));

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      fontFamily: GoogleFonts.inter().fontFamily,
      textTheme: TextTheme(
        displayLarge:   head(52, FontWeight.w700, -1.2),
        displayMedium:  head(40, FontWeight.w700, -0.8),
        headlineLarge:  head(30, FontWeight.w700, -0.5),
        headlineMedium: head(24, FontWeight.w700, -0.3),
        headlineSmall:  head(20, FontWeight.w600, -0.2),
        titleLarge:     body(17, FontWeight.w600, p.text),
        titleMedium:    body(15, FontWeight.w600, p.text),
        titleSmall:     body(13, FontWeight.w600, p.text),
        bodyLarge:      body(15, FontWeight.w400, p.text),
        bodyMedium:     body(14, FontWeight.w400, p.muted),
        bodySmall:      body(12, FontWeight.w400, p.muted),
        labelLarge:     GoogleFonts.jetBrainsMono(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: p.primary),
        labelMedium:    GoogleFonts.jetBrainsMono(fontSize: 11, fontWeight: FontWeight.w500, letterSpacing: 0.6, color: p.muted),
        labelSmall:     GoogleFonts.jetBrainsMono(fontSize: 10, fontWeight: FontWeight.w500, letterSpacing: 0.8, color: p.muted),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
        foregroundColor: p.text,
        titleTextStyle: head(20, FontWeight.w600, -0.2),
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
          side: BorderSide(color: isDark ? const Color(0xFF353B45) : GlassConstants.borderMedium),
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
          color: isDark ? const Color(0xFFE6E8EB) : const Color(0xFF16181D),
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: body(12, FontWeight.w500, isDark ? const Color(0xFF16181D) : Colors.white),
        waitDuration: const Duration(milliseconds: 400),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? const Color(0xFF1F242B) : const Color(0xFF16181D),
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
