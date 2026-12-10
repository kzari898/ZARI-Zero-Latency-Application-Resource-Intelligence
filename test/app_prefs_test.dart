// User classes (SRS): each one presets the settings sent to the engine
// (zari_settings.json). ZariBackend.Tests/SettingsAndProbesTests.cs parses
// the same values on the engine side.

import 'package:flutter_test/flutter_test.dart';
import 'package:zari/models/user_class.dart';
import 'package:zari/services/app_prefs_service.dart';

void main() {
  // Values the presets must overwrite, or keep when a class leaves them alone.
  const before = AppPrefs(predictionMode: 'smart', minChance: 0.30, minConfidence: 0.60,
      maxPreloadApps: 1, prelaunchHeavyApps: true, gamingModeAuto: true);

  Map<String, Object> publish(UserClass c) => AppPrefsNotifier.backendSettingsJson(before.withUserClass(c));

  test('General User: smart, 10% floor, 3 apps, no IDE pre-launch, no auto gaming, RAM 80%', () {
    final j = publish(UserClass.general);
    expect(j['user_role'], 'general');
    expect(j['prediction_mode'], 'smart');
    expect(j['min_chance'], 0.10);
    expect(j['max_preload_apps'], 3);
    expect(j['prelaunch_heavy_apps'], false);
    expect(j['gaming_mode_auto'], false);
    expect(j['min_confidence'], 0.60);   // not part of this preset
    expect(UserClass.general.ramThresholdPct, 80);
  });

  test('Power User / Developer: smart, 10% floor, 5 apps, IDE pre-launch, no auto gaming, RAM 85%', () {
    final j = publish(UserClass.developer);
    expect(j['user_role'], 'developer');
    expect(j['prediction_mode'], 'smart');
    expect(j['min_chance'], 0.10);
    expect(j['max_preload_apps'], 5);
    expect(j['prelaunch_heavy_apps'], true);
    expect(j['gaming_mode_auto'], false);
    expect(j['min_confidence'], 0.60);
    expect(UserClass.developer.ramThresholdPct, 85);
  });

  test('Gamer: strict at 85%, 2 apps, no IDE pre-launch, auto gaming, RAM 75%', () {
    final j = publish(UserClass.gamer);
    expect(j['user_role'], 'gamer');
    expect(j['prediction_mode'], 'strict');
    expect(j['min_confidence'], 0.85);
    expect(j['max_preload_apps'], 2);
    expect(j['prelaunch_heavy_apps'], false);
    expect(j['gaming_mode_auto'], true);
    expect(j['min_chance'], 0.30);       // not part of this preset
    expect(before.withUserClass(UserClass.gamer).preloadFloor, 0.85);
    expect(UserClass.gamer.ramThresholdPct, 75);
  });

  test('stored ids round-trip; unknown or missing ids are General User', () {
    for (final c in UserClass.values) {
      expect(UserClass.parse(c.id), c);
    }
    expect(UserClass.parse(null), UserClass.general);
    expect(UserClass.parse('admin'), UserClass.general);
    expect(const AppPrefs().userRole, 'general');
    expect(const AppPrefs().gamingModeAuto, isTrue);   // users who never chose keep the old behaviour
  });
}
