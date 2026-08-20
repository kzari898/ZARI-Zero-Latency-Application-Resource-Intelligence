import 'package:flutter_test/flutter_test.dart';
import 'package:zari/services/profile_service.dart';
import 'package:zari/services/app_prefs_service.dart';
import 'package:zari/services/sqlite_service.dart';

void main() {
  group('UserProfile Model & Personalization Tests', () {
    test('creates and serializes UserProfile with mandatory full name and nickname', () {
      const profile = UserProfile(
        fullName: 'Huzaifa Tariq',
        nickname: 'Huzaifa',
        age: 22,
        bio: 'Software Engineer & AI Researcher',
        onboarded: true,
        workStartTime: '09:00',
        workEndTime: '17:00',
        predictionAssistance: true,
        appPreloading: true,
        contextAwareness: true,
      );

      expect(profile.name, equals('Huzaifa'));
      expect(profile.fullName, equals('Huzaifa Tariq'));
      expect(profile.nickname, equals('Huzaifa'));
      expect(profile.displayNameWithNickname, equals('Huzaifa Tariq (Huzaifa)'));

      final json = profile.toJson();
      expect(json['fullName'], equals('Huzaifa Tariq'));
      expect(json['nickname'], equals('Huzaifa'));
      expect(json['workStartTime'], equals('09:00'));
      expect(json['predictionAssistance'], isTrue);

      final fromJson = UserProfile.fromJson(json);
      expect(fromJson.fullName, equals('Huzaifa Tariq'));
      expect(fromJson.nickname, equals('Huzaifa'));
      expect(fromJson.predictionAssistance, isTrue);
    });

    test('backward compatibility fallback for old name field', () {
      final oldJson = {
        'name': 'Legacy User',
        'age': 25,
      };

      final profile = UserProfile.fromJson(oldJson);
      expect(profile.fullName, equals('Legacy User'));
      expect(profile.nickname, equals('Legacy User'));
      expect(profile.name, equals('Legacy User'));
    });
  });

  group('AppPrefs Model & 8-Category Configuration Tests', () {
    test('default settings initialized correctly', () {
      const prefs = AppPrefs();
      expect(prefs.startWithWindows, isTrue);
      expect(prefs.runInBackground, isTrue);
      expect(prefs.predictionEngineEnabled, isTrue);
      expect(prefs.predictionFrequency, equals('balanced'));
      expect(prefs.minConfidence, equals(0.85));
      expect(prefs.appPreloadingEnabled, isTrue);
      expect(prefs.maxPreloadApps, equals(3));
      expect(prefs.greenReduceBg, isTrue);
      expect(prefs.greenBatteryThreshold, equals(20));
      expect(prefs.contextAwarenessEnabled, isTrue);
      expect(prefs.localProcessingOnly, isFalse);
      expect(prefs.dataRetentionDays, equals(30));
    });

    test('updates settings and persists pinned/blacklisted apps', () {
      var prefs = const AppPrefs();
      prefs = prefs.copyWith(
        predictionFrequency: 'high',
        minConfidence: 0.90,
        pinnedApps: ['Code.exe', 'Chrome.exe'],
        blacklistedApps: ['Spotify.exe'],
      );

      expect(prefs.predictionFrequency, equals('high'));
      expect(prefs.minConfidence, equals(0.90));
      expect(prefs.pinnedApps, contains('Code.exe'));
      expect(prefs.blacklistedApps, contains('Spotify.exe'));
    });
  });

  group('PredictionSummary Metric Calculations', () {
    test('formats prediction accuracy and counts correctly', () {
      const summary = PredictionSummary(
        totalInferences: 1540,
        successfulInferences: 1460,
        accuracy: 94.8,
        preloadsCount: 320,
        totalLogs: 5400,
        totalSchedules: 4,
      );

      expect(summary.totalInferences, equals(1540));
      expect(summary.successfulInferences, equals(1460));
      expect(summary.accuracy, equals(94.8));
      expect(summary.accuracyFormatted, equals('94.8%'));
      expect(summary.preloadsCount, equals(320));
      expect(summary.totalLogs, equals(5400));
      expect(summary.totalSchedules, equals(4));
    });
  });
}
