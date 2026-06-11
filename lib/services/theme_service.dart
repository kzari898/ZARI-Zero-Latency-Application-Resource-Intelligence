// ============================================================
//  services/theme_service.dart
//  ThemeMode provider backed by SharedPreferences.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kThemeKey = 'zari_theme_mode';

final themeModeProvider =
    AsyncNotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends AsyncNotifier<ThemeMode> {
  @override
  Future<ThemeMode> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw   = prefs.getString(_kThemeKey) ?? 'light';
    return raw == 'dark' ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> setMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _kThemeKey, mode == ThemeMode.dark ? 'dark' : 'light');
    state = AsyncData(mode);
  }

  Future<void> toggle() async {
    final current = state.value ?? ThemeMode.light;
    await setMode(current == ThemeMode.light ? ThemeMode.dark : ThemeMode.light);
  }
}
