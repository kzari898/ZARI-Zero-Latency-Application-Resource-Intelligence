// Links between the Flutter app and the background engine, plus the
// encrypted profile backup and the RAM chart range.

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zari/services/app_prefs_service.dart';
import 'package:zari/services/engine_status_service.dart';
import 'package:zari/services/green_mode_service.dart';
import 'package:zari/services/profile_backup_service.dart';
import 'package:zari/services/ram_history_service.dart';

void main() {
  group('Encrypted profile backup (FR4.2)', () {
    test('round-trips and the ciphertext does not contain the data', () async {
      final salt = BackupCrypto.randomBytes(16);
      final key = await BackupCrypto.deriveKey('correct horse battery staple', salt, rounds: 1000);
      final blob = await BackupCrypto.encryptJson({'max_preload_apps': '2', 'pinned': 'Spotify'}, key, salt, rounds: 1000);
      expect(String.fromCharCodes(blob.cipherText).contains('Spotify'), isFalse);
      final back = await BackupCrypto.decryptJson(EncryptedBlob.fromMap(blob.toMap()), key);
      expect(back['pinned'], 'Spotify');
    });

    test('a different password cannot decrypt it', () async {
      final salt = BackupCrypto.randomBytes(16);
      final key = await BackupCrypto.deriveKey('right password', salt, rounds: 1000);
      final wrong = await BackupCrypto.deriveKey('wrong password', salt, rounds: 1000);
      final blob = await BackupCrypto.encryptJson({'a': 1}, key, salt, rounds: 1000);
      expect(() => BackupCrypto.decryptJson(blob, wrong), throwsA(isA<SecretBoxAuthenticationError>()));
    });

    test('same password + salt gives the same key on another PC', () async {
      final salt = BackupCrypto.randomBytes(16);
      expect(await BackupCrypto.deriveKey('pw', salt, rounds: 1000), await BackupCrypto.deriveKey('pw', salt, rounds: 1000));
    });
  });

  group('RAM chart range', () {
    test('steady RAM gets a readable 10-point window, not a flat squashed line', () {
      final r = ramChartRange([45.0, 45.2, 45.1]);
      expect(r.max - r.min, greaterThanOrEqualTo(10));
      expect(r.min, lessThan(45));
      expect(r.max, greaterThan(45.2));
    });

    test('stays inside 0..100 and covers all values', () {
      final r = ramChartRange([97.0, 99.5]);
      expect(r.max, 100);
      expect(r.min, lessThanOrEqualTo(97));
      final low = ramChartRange([1.0, 3.0]);
      expect(low.min, 0);
    });
  });

  group('Engine status file', () {
    test('parses the fields the dashboard shows', () {
      final s = EngineStatus.fromJson({
        'updated_at': DateTime.now().toIso8601String(),
        'poll_seconds': 3.0,
        'green_mode': false,
        'safety': {'ok': false, 'reason': 'CPU 62 °C ≥ 50 °C', 'cpu_temp_c': 62.0, 'temp_threshold_c': 50.0},
        'prediction': {'app': 'edge', 'confidence': 0.6, 'model': 'Forest', 'verifier': 'edge', 'agreed': true},
        'preloads': [
          {'app': 'android studio', 'source': 'pinned', 'probability': 0.28, 'state': 'warm'},
        ],
        'ram_managed_today': {'warmed_mb': 2700.0, 'freed_mb': 12.5, 'zombies_killed': 1},
        'hit_rate_7d': {'hits': 7, 'misses': 3, 'rate': 0.7},
        'model_health': {'primary': 'forest'},
        'installed': {'unavailable': ['gun']},
      });
      expect(s.isLive, isTrue);
      expect(s.safetyOk, isFalse);
      expect(s.cpuTempC, 62);
      expect(s.preloads.single.app, 'android studio');
      expect(s.ramManagedMb, closeTo(2712.5, 1e-9));
      expect(s.hitRate, 0.7);
      expect(s.unavailableApps, ['gun']);
    });

    test('an old status means the engine is not running', () {
      final s = EngineStatus.fromJson({'updated_at': '2020-01-01T00:00:00'});
      expect(s.isLive, isFalse);
      expect(s.preloads, isEmpty);
    });
  });

  test('settings sent to the engine include triggers and gaming switches', () {
    final j = AppPrefsNotifier.backendSettingsJson(const AppPrefs(triggerUnlock: false, gamingKeepScreenOn: false, predictionNotifications: false));
    expect(j['prediction_notifications'], false);   // engine toasts obey the Settings switch
    expect(j['prelaunch_heavy_apps'], true);        // default on
    expect(j['trigger_unlock'], false);
    expect(j['trigger_boot'], true);
    expect(j['gaming_keep_screen_on'], false);
    expect(j['gaming_snooze_notifications'], true);
  });

  test('prediction mode and minimum chance reach the engine; floor follows the mode', () {
    const smart = AppPrefs(minChance: 0.25);
    final j = AppPrefsNotifier.backendSettingsJson(smart);
    expect(j['prediction_mode'], 'smart');   // default
    expect(j['min_chance'], 0.25);
    expect(smart.preloadFloor, 0.25);
    expect(const AppPrefs(predictionMode: 'strict', minConfidence: 0.85, minChance: 0.25).preloadFloor, 0.85);
  });

  test('Green Mode as stored by the switch is read back as on/off for the engine', () {
    // The switch stores '1'/'0'; the settings file used to check for 'true',
    // so the engine never saw Green Mode on.
    expect(GreenModeNotifier.isOn(GreenModeNotifier.encode(true)), isTrue);
    expect(GreenModeNotifier.isOn(GreenModeNotifier.encode(false)), isFalse);
    expect(GreenModeNotifier.isOn('1'), isTrue);    // value already in existing databases
    expect(GreenModeNotifier.isOn(null), isFalse);  // never set
  });
}
