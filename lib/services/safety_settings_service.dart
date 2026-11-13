// ============================================================
//  services/safety_settings_service.dart
//  Persists user-configurable safety thresholds to SQLite.
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_prefs_service.dart';
import 'sqlite_service.dart';

// ── Model ─────────────────────────────────────────────────────
class SafetySettings {
  static const double defaultTempC = 75.0; // spec said 40; raised to 75 (2026-11-13)

  final double tempThresholdC;
  final double batteryThresholdPct; // default 20

  const SafetySettings({
    this.tempThresholdC = defaultTempC,
    this.batteryThresholdPct = 20.0,
  });

  SafetySettings copyWith({double? tempThresholdC, double? batteryThresholdPct}) =>
      SafetySettings(
        tempThresholdC: tempThresholdC ?? this.tempThresholdC,
        batteryThresholdPct: batteryThresholdPct ?? this.batteryThresholdPct,
      );
}

// ── Notifier ──────────────────────────────────────────────────
class SafetySettingsNotifier extends AsyncNotifier<SafetySettings> {
  static const _keyTemp    = 'safety_temp_threshold';
  static const _keyBattery = 'safety_battery_threshold';

  @override
  Future<SafetySettings> build() async {
    // Thresholds also apply to the background engine (zari_settings.json).
    listenSelf((_, __) => AppPrefsNotifier.republish());
    final db = DatabaseHelper.instance;
    final tempStr    = await db.getSetting(_keyTemp);
    final batteryStr = await db.getSetting(_keyBattery);

    return SafetySettings(
      tempThresholdC:       double.tryParse(tempStr ?? '') ?? SafetySettings.defaultTempC,
      batteryThresholdPct:  batteryStr != null ? double.tryParse(batteryStr) ?? 20.0 : 20.0,
    );
  }

  Future<void> setTempThreshold(double value) async {
    final clamped = value.clamp(30.0, 80.0);
    await DatabaseHelper.instance.setSetting(_keyTemp, clamped.toString());
    state = AsyncData((state.value ?? const SafetySettings())
        .copyWith(tempThresholdC: clamped));
  }

  Future<void> setBatteryThreshold(double value) async {
    final clamped = value.clamp(5.0, 50.0);
    await DatabaseHelper.instance.setSetting(_keyBattery, clamped.toString());
    state = AsyncData((state.value ?? const SafetySettings())
        .copyWith(batteryThresholdPct: clamped));
  }

  Future<void> resetToDefaults() async {
    await DatabaseHelper.instance.setSetting(_keyTemp, SafetySettings.defaultTempC.toString());
    await DatabaseHelper.instance.setSetting(_keyBattery, '20.0');
    state = const AsyncData(SafetySettings());
  }
}

// ── Provider ──────────────────────────────────────────────────
final safetySettingsProvider =
    AsyncNotifierProvider<SafetySettingsNotifier, SafetySettings>(
  SafetySettingsNotifier.new,
);
