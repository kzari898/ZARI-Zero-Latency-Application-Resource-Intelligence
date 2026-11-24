import 'package:flutter_test/flutter_test.dart';
import 'package:zari/services/app_prefs_service.dart';

void main() {
  group('ModelInfo shows no invented numbers', () {
    test('untrained model shows placeholders', () {
      const info = ModelInfo();
      expect(info.accuracyLabel, '--');
      expect(info.datasetLabel, '--');
      expect(info.trainedAtLabel, 'Not trained yet');
      expect(info.heldOutSummary(3), '');
      expect(info.preloadAccuracyLabel(3), '--');
    });

    test('trained model shows held-out metrics', () {
      const info = ModelInfo(
        accuracy: 0.856, datasetRows: 5395,
        top3Accuracy: 0.924, baselineAccuracy: 0.908, splitMethod: 'chronological',
      );
      expect(info.accuracyLabel, '85.6%');
      expect(info.datasetLabel, '5.4K');
      expect(info.preloadAccuracyLabel(3), '92.4%');
      expect(info.preloadAccuracyLabel(1), '85.6%');
      expect(info.preloadAccuracyLabel(2), '--');   // old status file: no top_k yet
      expect(info.heldOutSummary(3), 'first guess 85.6% · baseline 90.8%');
      expect(info.heldOutSummary(1), 'baseline 90.8%');
    });

    test('accuracy follows the preload count', () {
      const info = ModelInfo(accuracy: 0.55, top3Accuracy: 0.77, topK: [0.55, 0.63, 0.77, 0.84, 0.9]);
      expect(info.preloadAccuracyLabel(1), '55.0%');
      expect(info.preloadAccuracyLabel(2), '63.0%');
      expect(info.preloadAccuracyLabel(5), '90.0%');
      expect(info.preloadAccuracyLabel(9), '90.0%');   // clamped to 5 slots
    });
  });

  group('LiveHitRate', () {
    test('no scored predictions -> no rate', () {
      const r = LiveHitRate(hits: 0, misses: 0, days: 7);
      expect(r.rate, isNull);
      expect(r.label, '--');
    });

    test('rate = hits / (hits + misses)', () {
      const r = LiveHitRate(hits: 3, misses: 1, days: 7);
      expect(r.scored, 4);
      expect(r.rate, 0.75);
      expect(r.label, '75.0%');
    });
  });
}
