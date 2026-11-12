// Flutter's neural-network input must equal what the network was trained on
// (build_features() in scripts/auto_retrain_service.py). Expected rows were
// produced by running build_features on the same three contexts.

import 'package:flutter_test/flutter_test.dart';
import 'package:zari/models/context_vector.dart';
import 'package:zari/screens/inference/feature_inference_screen.dart';
import 'package:zari/services/app_prefs_service.dart';
import 'package:zari/services/tflite_inference.dart';

void main() {
  group('FeatureEngineeringEngine matches the Python training features', () {
    final engine = FeatureEngineeringEngine();
    final cases = <(RawContextSnapshot, List<double>)>[
      (
        RawContextSnapshot(
          capturedAt: DateTime(2026, 11, 12, 14), // Thursday
          wifiConnected: true, wifiSignalDbm: -55,
          bluetoothEnabled: true, bluetoothConnectedDevices: 3,
          batteryPercent: 64, isCharging: false, temperatureCelsius: 61.5,
          ramUsagePercent: 72.3, activeAppCount: 7,
        ),
        [0.608696, 0.5, 0, 1, 0.642857, 1, 0.3, 0.64, 0, 0.51875, 0.723, 0.14],
      ),
      (
        RawContextSnapshot(
          capturedAt: DateTime(2026, 11, 15, 23), // Sunday, signal + temperature missing
          wifiConnected: false,
          bluetoothEnabled: false, bluetoothConnectedDevices: 0,
          batteryPercent: 100, isCharging: true,
          ramUsagePercent: 40, activeAppCount: 60,
        ),
        [1, 1, 1, 0, 0.285714, 0, 0, 1, 1, 0.3125, 0.4, 1],
      ),
      (
        RawContextSnapshot(
          capturedAt: DateTime(2026, 11, 16, 0), // Monday, values outside the clip bounds
          wifiConnected: true, wifiSignalDbm: -20,
          bluetoothEnabled: true, bluetoothConnectedDevices: 15,
          batteryPercent: 5, isCharging: false, temperatureCelsius: 10,
          ramUsagePercent: 99, activeAppCount: 0,
        ),
        [0, 0, 0, 1, 1, 1, 1, 0.05, 0, 0, 0.99, 0],
      ),
    ];
    for (final (i, (raw, expected)) in cases.indexed) {
      test('case $i', () {
        final f = engine.engineer(raw).features;
        expect(f.length, 12);
        for (var k = 0; k < 12; k++) {
          expect(f[k], closeTo(expected[k], 1e-5), reason: 'feature $k');
        }
      });
    }
  });

  group('TFLite output handling', () {
    test('softmax output is used as-is (no second softmax)', () {
      final out = [0.9, 0.05, 0.03, 0.02];
      expect(TFLiteInferenceService.toProbabilities(out), out);
    });

    test('old logits-style output still becomes probabilities', () {
      final p = TFLiteInferenceService.toProbabilities([2.0, -1.0, 0.5]);
      expect(p.reduce((a, b) => a + b), closeTo(1, 1e-9));
      expect(p.first, greaterThan(p.last));
    });

    test('labels file parses one app per line', () {
      expect(TFLiteInferenceService.parseLabels('edge\r\nvs code\n\n spotify \n'),
          ['edge', 'vs code', 'spotify']);
    });
  });

  group('Preload selection', () {
    test('removing the open app renormalises the rest, best first', () {
      final r = renormaliseProbabilities([
        AppProbability(appName: 'spotify', probability: 0.1),
        AppProbability(appName: 'vs code', probability: 0.3),
      ]);
      expect(r.map((p) => p.appName), ['vs code', 'spotify']);
      expect(r.first.probability, closeTo(0.75, 1e-9));
    });

    test('backend settings carry the preload count, pinned and blacklist', () {
      final j = AppPrefsNotifier.backendSettingsJson(const AppPrefs(
        maxPreloadApps: 2,
        pinnedApps: ['Spotify'],
        blacklistedApps: ['Steam'],
      ));
      expect(j['max_preload_apps'], 2);
      expect(j['pinned_apps'], ['Spotify']);
      expect(j['blacklisted_apps'], ['Steam']);
      expect(j['app_preload_enabled'], true);
    });
  });
}
