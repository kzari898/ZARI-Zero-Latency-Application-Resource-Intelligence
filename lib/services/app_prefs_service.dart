// ============================================================
//  services/app_prefs_service.dart
//  AppPrefsService – pinned apps, blacklisted apps, model info,
//  prediction engine configurations, privacy & telemetry settings.
//  Backed by the SQLite app_settings key-value store.
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import '../models/user_class.dart';
import 'app_name_matcher.dart';
import 'green_mode_service.dart';
import 'safety_settings_service.dart';
import 'sqlite_service.dart';
import 'zari_data_dir.dart';


// ── SQLite Setting Keys ──────────────────────────────────────
const _kPinned             = 'pinned_apps';
const _kBlacklisted        = 'blacklisted_apps';
const _kModelDate          = 'model_trained_at';
const _kModelAcc           = 'model_accuracy';
const _kDatasetRows        = 'model_dataset_rows';
const _kModelVersion       = 'model_version';
const _kTimeSavedSec       = 'time_saved_seconds';
const _kPreloadCount       = 'preloads_count';

// General Keys
const _kStartWithWindows    = 'start_with_windows';
const _kRunInBackground     = 'run_in_background';
const _kAutoCloudSync       = 'auto_cloud_sync';

// Prediction Engine Keys
const _kPredEngineEnabled   = 'pred_engine_enabled';
const _kPredFrequency       = 'pred_frequency';        // 'low' (15s), 'balanced' (5s), 'high' (3s)
const _kMinConfidence       = 'min_confidence';        // 0.50 to 0.95
const _kPredictionMode      = 'prediction_mode';       // 'smart' | 'strict'
const _kMinChance           = 'min_chance';            // 0.05 to 0.50 (Smart mode floor)
const _kAppPreloadEnabled   = 'app_preload_enabled';
const _kMaxPreloadApps      = 'max_preload_apps';      // 1 to 5
const _kPrelaunchHeavy      = 'prelaunch_heavy_apps';  // start Java IDEs early
const _kTriggerBoot = 'trigger_boot';
const _kTriggerUnlock = 'trigger_unlock';
const _kTriggerAudio = 'trigger_audio';
const _kGamingSnooze = 'gaming_snooze_notifications';
const _kGamingKeepScreenOn = 'gaming_keep_screen_on';
const _kPredNotifications   = 'pred_notifications';
const _kUserRole            = 'user_role';             // UserClass id of the last preset applied
const _kGamingModeAuto      = 'gaming_mode_auto';      // engine turns on gaming mode when a game starts

// Green Mode Granular Keys
const _kGreenReduceBg       = 'green_reduce_bg';
const _kGreenReducePreload  = 'green_reduce_preload';
const _kGreenAutoLowBattery = 'green_auto_low_battery';
const _kGreenBatteryThresh  = 'green_battery_thresh';  // 10 to 30%

// Context & Data Keys
const _kContextAwareEnabled = 'context_aware_enabled';
const _kContextLogEnabled   = 'context_log_enabled';
const _kAppTrackingEnabled  = 'app_tracking_enabled';
const _kStoreContextHist    = 'store_context_hist';
const _kDataRetentionDays   = 'data_retention_days';   // 7, 15, 30, 90, 0 (forever)

// Privacy Keys
const _kLocalProcessOnly    = 'local_process_only';
const _kShareDiagnostic     = 'share_diagnostic';

// Appearance Keys
const _kAccentColor         = 'accent_color';          // 'cyan', 'violet', 'green', 'amber', 'coral'
const _kAnimationsEnabled   = 'animations_enabled';

// Auto-Retrain Keys
const _kAutoRetrainEnabled  = 'auto_retrain_enabled';   // bool: auto-trigger retraining
const _kRetrainFreqDays     = 'retrain_frequency_days'; // int: 7, 14, 30
const _kModelSource         = 'model_source';           // 'personal' | 'hybrid'

// ── Model ────────────────────────────────────────────────────
class AppPrefs {
  final List<String> pinnedApps;
  final List<String> blacklistedApps;
  final ModelInfo?   modelInfo;
  final double       timeSavedSeconds;
  final int          preloadCount;

  // General
  final bool   startWithWindows;
  final bool   runInBackground;
  final bool   autoCloudSync;

  // Prediction Engine
  final bool   predictionEngineEnabled;
  final String predictionFrequency; // 'low', 'balanced', 'high'
  final double minConfidence;       // 0.50 – 0.95 ("Confidence bar")
  /// 'smart': warm from [minChance] up, notify with the 30-min gap (bar skips it).
  /// 'strict': warm and notify only at [minConfidence] or more (SDS LI-2).
  final String predictionMode;
  final double minChance;           // 0.05 – 0.50, Smart mode only
  final bool   appPreloadingEnabled;
  final int    maxPreloadApps;      // 1 – 5
  final bool   prelaunchHeavyApps;  // start Android Studio etc. early (default on)
  // Context triggers (FR3.1) and gaming-mode switches (FR7.2)
  final bool   triggerBoot;
  final bool   triggerUnlock;
  final bool   triggerAudio;
  final bool   gamingSnooze;
  final bool   gamingKeepScreenOn;
  final bool   predictionNotifications;
  /// User class (general | developer | gamer) whose presets were last applied.
  final String userRole;
  /// Engine applies the game booster by itself when a game starts (default on: the behaviour before user classes).
  final bool   gamingModeAuto;

  // Green Mode
  final bool   greenReduceBg;
  final bool   greenReducePreload;
  final bool   greenAutoLowBattery;
  final int    greenBatteryThreshold;

  // Context & Data
  final bool   contextAwarenessEnabled;
  final bool   contextLoggingEnabled;
  final bool   appTrackingEnabled;
  final bool   storeContextHistory;
  final int    dataRetentionDays;

  // Privacy
  final bool   localProcessingOnly;
  final bool   shareDiagnosticData;

  // Appearance
  final String accentColor;
  final bool   animationsEnabled;

  // Auto-Retrain
  final bool   autoRetrainEnabled;
  final int    retrainFrequencyDays; // 7, 14, 30
  final String modelSource;          // 'personal' | 'hybrid'

  const AppPrefs({
    this.pinnedApps              = const [],
    this.blacklistedApps         = const [],
    this.modelInfo,
    this.timeSavedSeconds        = 0.0,
    this.preloadCount            = 0,
    this.startWithWindows        = true,
    this.runInBackground         = true,
    this.autoCloudSync           = true,
    this.predictionEngineEnabled = true,
    this.predictionFrequency     = 'balanced',
    this.minConfidence           = 0.85,
    this.predictionMode          = 'smart',
    this.minChance               = 0.10,
    this.appPreloadingEnabled    = true,
    this.maxPreloadApps          = 5,   // default 5 (2026-12-10)
    this.prelaunchHeavyApps      = true,
    this.triggerBoot = true,
    this.triggerUnlock = true,
    this.triggerAudio = true,
    this.gamingSnooze = true,
    this.gamingKeepScreenOn = true,
    this.predictionNotifications = true,
    this.userRole                = 'general',
    this.gamingModeAuto          = true,
    this.greenReduceBg           = true,
    this.greenReducePreload      = true,
    this.greenAutoLowBattery     = true,
    this.greenBatteryThreshold   = 20,
    this.contextAwarenessEnabled = true,
    this.contextLoggingEnabled   = true,
    this.appTrackingEnabled      = true,
    this.storeContextHistory     = true,
    this.dataRetentionDays       = 30,
    this.localProcessingOnly     = false,
    this.shareDiagnosticData     = false,
    this.accentColor             = 'cyan',
    this.animationsEnabled       = true,
    this.autoRetrainEnabled      = true,
    this.retrainFrequencyDays    = 7,
    this.modelSource             = 'personal',
  });

  /// Lowest probability that is preloaded, as PreloadPlanner.Floor (C#):
  /// the confidence bar in Strict mode, else the minimum chance.
  double get preloadFloor => predictionMode == 'strict' ? minConfidence : minChance;

  /// These settings with [c]'s presets applied (the RAM limit is a Safety setting: [UserClass.ramThresholdPct]).
  AppPrefs withUserClass(UserClass c) => copyWith(
        userRole: c.id,
        predictionMode: c.predictionMode,
        minChance: c.minChance,
        minConfidence: c.minConfidence,
        maxPreloadApps: c.maxPreloadApps,
        prelaunchHeavyApps: c.prelaunchHeavyApps,
        gamingModeAuto: c.gamingModeAuto,
      );

  String get timeSavedLabel {
    if (timeSavedSeconds <= 0) return '0.0s';
    if (timeSavedSeconds < 60) {
      return '${timeSavedSeconds.toStringAsFixed(1)}s';
    } else if (timeSavedSeconds < 3600) {
      final mins = timeSavedSeconds / 60;
      return '${mins.toStringAsFixed(1)} min';
    } else {
      final hours = timeSavedSeconds / 3600;
      return '${hours.toStringAsFixed(1)} hrs';
    }
  }

  AppPrefs copyWith({
    List<String>? pinnedApps,
    List<String>? blacklistedApps,
    ModelInfo?    modelInfo,
    double?       timeSavedSeconds,
    int?          preloadCount,
    bool?         startWithWindows,
    bool?         runInBackground,
    bool?         autoCloudSync,
    bool?         predictionEngineEnabled,
    String?       predictionFrequency,
    double?       minConfidence,
    String?       predictionMode,
    double?       minChance,
    bool?         appPreloadingEnabled,
    int?          maxPreloadApps,
    bool?         prelaunchHeavyApps,
    bool?         triggerBoot,
    bool?         triggerUnlock,
    bool?         triggerAudio,
    bool?         gamingSnooze,
    bool?         gamingKeepScreenOn,
    bool?         predictionNotifications,
    String?       userRole,
    bool?         gamingModeAuto,
    bool?         greenReduceBg,
    bool?         greenReducePreload,
    bool?         greenAutoLowBattery,
    int?          greenBatteryThreshold,
    bool?         contextAwarenessEnabled,
    bool?         contextLoggingEnabled,
    bool?         appTrackingEnabled,
    bool?         storeContextHistory,
    int?          dataRetentionDays,
    bool?         localProcessingOnly,
    bool?         shareDiagnosticData,
    String?       accentColor,
    bool?         animationsEnabled,
    bool?         autoRetrainEnabled,
    int?          retrainFrequencyDays,
    String?       modelSource,
  }) => AppPrefs(
    pinnedApps:              pinnedApps              ?? this.pinnedApps,
    blacklistedApps:         blacklistedApps         ?? this.blacklistedApps,
    modelInfo:               modelInfo               ?? this.modelInfo,
    timeSavedSeconds:        timeSavedSeconds        ?? this.timeSavedSeconds,
    preloadCount:            preloadCount            ?? this.preloadCount,
    startWithWindows:        startWithWindows        ?? this.startWithWindows,
    runInBackground:         runInBackground         ?? this.runInBackground,
    autoCloudSync:           autoCloudSync           ?? this.autoCloudSync,
    predictionEngineEnabled: predictionEngineEnabled ?? this.predictionEngineEnabled,
    predictionFrequency:     predictionFrequency     ?? this.predictionFrequency,
    minConfidence:           minConfidence           ?? this.minConfidence,
    predictionMode:          predictionMode          ?? this.predictionMode,
    minChance:               minChance               ?? this.minChance,
    appPreloadingEnabled:    appPreloadingEnabled    ?? this.appPreloadingEnabled,
    maxPreloadApps:          maxPreloadApps          ?? this.maxPreloadApps,
    prelaunchHeavyApps:      prelaunchHeavyApps      ?? this.prelaunchHeavyApps,
    triggerBoot: triggerBoot ?? this.triggerBoot,
    triggerUnlock: triggerUnlock ?? this.triggerUnlock,
    triggerAudio: triggerAudio ?? this.triggerAudio,
    gamingSnooze: gamingSnooze ?? this.gamingSnooze,
    gamingKeepScreenOn: gamingKeepScreenOn ?? this.gamingKeepScreenOn,
    predictionNotifications: predictionNotifications ?? this.predictionNotifications,
    userRole:                userRole                ?? this.userRole,
    gamingModeAuto:          gamingModeAuto          ?? this.gamingModeAuto,
    greenReduceBg:           greenReduceBg           ?? this.greenReduceBg,
    greenReducePreload:      greenReducePreload      ?? this.greenReducePreload,
    greenAutoLowBattery:     greenAutoLowBattery     ?? this.greenAutoLowBattery,
    greenBatteryThreshold:   greenBatteryThreshold   ?? this.greenBatteryThreshold,
    contextAwarenessEnabled: contextAwarenessEnabled ?? this.contextAwarenessEnabled,
    contextLoggingEnabled:   contextLoggingEnabled   ?? this.contextLoggingEnabled,
    appTrackingEnabled:      appTrackingEnabled      ?? this.appTrackingEnabled,
    storeContextHistory:     storeContextHistory     ?? this.storeContextHistory,
    dataRetentionDays:       dataRetentionDays       ?? this.dataRetentionDays,
    localProcessingOnly:     localProcessingOnly     ?? this.localProcessingOnly,
    shareDiagnosticData:     shareDiagnosticData     ?? this.shareDiagnosticData,
    accentColor:             accentColor             ?? this.accentColor,
    animationsEnabled:       animationsEnabled       ?? this.animationsEnabled,
    autoRetrainEnabled:      autoRetrainEnabled      ?? this.autoRetrainEnabled,
    retrainFrequencyDays:    retrainFrequencyDays    ?? this.retrainFrequencyDays,
    modelSource:             modelSource             ?? this.modelSource,
  );
}

class ModelInfo {
  final DateTime? trainedAt;
  final double?   accuracy;   // 0.0–1.0
  final int?      datasetRows;
  final String    version;
  final int       numClasses;
  final String?   modelType;
  /// Held-out metrics from training_status.json `metrics` (null if absent).
  final double?   top3Accuracy;
  /// topK[k-1] = next app among the k best (k = 1..5), held-out (training_status.json rf.top_k).
  final List<double>? topK;
  final double?   baselineAccuracy;   // "most-used app this hour"
  final String?   splitMethod;        // chronological | random

  const ModelInfo({
    this.trainedAt,
    this.accuracy,
    this.datasetRows,
    this.version = '1.2.0',
    this.numClasses = 7,
    this.modelType,
    this.top3Accuracy,
    this.topK,
    this.baselineAccuracy,
    this.splitMethod,
  });

  /// No invented numbers: '--' until a model has actually been trained.
  String get trainedAtLabel {
    if (trainedAt == null) return 'Not trained yet';
    final d = trainedAt!;
    return '${d.day.toString().padLeft(2, '0')} '
        '${_monthName(d.month)} ${d.year}  '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  String get accuracyLabel => _pct(accuracy);

  /// Headline for a user who preloads [slots] apps: was the next app among them?
  /// Older status files have only top-1 / top-3; any other count shows '--' until the next retrain.
  double? preloadAccuracyFor(int slots) {
    final k = slots.clamp(1, 5);
    if (topK != null && topK!.length >= k) return topK![k - 1];
    if (k == 1) return accuracy;
    if (k == 3) return top3Accuracy;
    return null;
  }

  String preloadAccuracyLabel(int slots) => _pct(preloadAccuracyFor(slots));

  String get datasetLabel =>
      datasetRows == null ? '--' : _formatNumber(datasetRows!);

  /// Next to the headline, e.g. "first guess 85.6% · baseline 90.8%" (empty when not available).
  /// With 1 preload the headline already is the first guess.
  String heldOutSummary(int slots) => [
        if (slots > 1 && accuracy != null) 'first guess ${_pct(accuracy)}',
        if (baselineAccuracy != null) 'baseline ${_pct(baselineAccuracy)}',
      ].join(' · ');

  static String _pct(double? v) => v == null ? '--' : '${(v * 100).toStringAsFixed(1)}%';

  static String _monthName(int m) => const [
    '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ][m];

  static String _formatNumber(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000)    return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }
}

// ── Inference history record ──────────────────────────────────
class InferenceRecord {
  final String    id;
  final String    predictedApp;
  final double    confidence;
  final bool?     wasCorrect;
  final DateTime  predictedAt;

  const InferenceRecord({
    required this.id,
    required this.predictedApp,
    required this.confidence,
    required this.wasCorrect,
    required this.predictedAt,
  });

  factory InferenceRecord.fromMap(Map<String, dynamic> m) {
    DateTime dt;
    final rawDate = m['predicted_at'] ?? m['PredictedAt'];
    if (rawDate is int) {
      dt = DateTime.fromMillisecondsSinceEpoch(rawDate);
    } else if (rawDate is String) {
      dt = DateTime.tryParse(rawDate) ?? DateTime.now();
    } else {
      dt = DateTime.now();
    }

    final rawCorrect = m['was_correct'] ?? m['WasCorrect'];
    bool? wasCorrect;
    if (rawCorrect == 1) {
      wasCorrect = true;
    } else if (rawCorrect == 0) {
      wasCorrect = false;
    } else {
      wasCorrect = null;
    }

    return InferenceRecord(
      id:           (m['id'] ?? m['Id'] ?? '') as String,
      predictedApp: (m['predicted_app'] ?? m['PredictedApp'] ?? 'Unknown') as String,
      confidence:   ((m['confidence'] ?? m['Confidence'] ?? 0.0) as num).toDouble(),
      wasCorrect:   wasCorrect,
      predictedAt:  dt,
    );
  }
}

// ── Provider ─────────────────────────────────────────────────
final appPrefsProvider =
    AsyncNotifierProvider<AppPrefsNotifier, AppPrefs>(AppPrefsNotifier.new);

final inferenceHistoryProvider =
    FutureProvider.autoDispose<List<InferenceRecord>>((ref) async {
  try {
    final db   = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'inference_history',
      orderBy: 'predicted_at DESC',
      limit: 30,
    );
    if (rows.isNotEmpty) {
      return rows.map(InferenceRecord.fromMap).toList();
    }
  } catch (e) {
    debugPrint('[inferenceHistoryProvider] Local DB query: $e');
  }

  // ── Fallback: Bridge directly to the C# Backend's shared zari.db ──
  if (Platform.isWindows) {
    // The engine's DB is Documents\ZARI_Data\zari.db (C:\ZARI\zari.db is an old, unused copy).
    final candidates = [(await zariDataFile('zari.db')).path];

    for (final path in candidates) {
      final file = File(path);
      if (file.existsSync()) {
        Database? sharedDb;
        try {
          sharedDb = await openReadOnlyDatabase(path);
          final rows = await sharedDb.rawQuery(
            'SELECT Id, PredictedApp, Confidence, WasCorrect, PredictedAt FROM InferenceHistory ORDER BY PredictedAt DESC LIMIT 30'
          );
          if (rows.isNotEmpty) {
            final records = rows.map(InferenceRecord.fromMap).toList();
            // Cache recent rows into local SQLite asynchronously so subsequent queries are fast
            Future.microtask(() async {
              try {
                final localDb = await DatabaseHelper.instance.database;
                for (final r in records.take(15)) {
                  await localDb.insert(
                    'inference_history',
                    {
                      'id': r.id.isNotEmpty ? r.id : DateTime.now().millisecondsSinceEpoch.toString(),
                      'user_id': 'local',
                      'predicted_app': r.predictedApp,
                      'confidence': r.confidence,
                      'was_correct': r.wasCorrect == null ? -1 : (r.wasCorrect! ? 1 : 0),
                      'predicted_at': r.predictedAt.millisecondsSinceEpoch,
                    },
                    conflictAlgorithm: ConflictAlgorithm.ignore,
                  );
                }
              } catch (_) {}
            });
            return records;
          }
        } catch (err) {
          debugPrint('[inferenceHistoryProvider] Failed to read from $path: $err');
        } finally {
          await sharedDb?.close();
        }
      }
    }
  }

  return [];
});

// ══════════════════════════════════════════════════════════════
//  Live hit rate (scored by the C# LaunchScorer): one row per app
//  the user launched; WasCorrect 1 = hit (ZARI had it predicted /
//  preloaded), 0 = miss. Counted only since AppSettings
//  'hit_scoring_since' (older rows used a 10-minute rule).
// ══════════════════════════════════════════════════════════════
class LiveHitRate {
  final int hits;
  final int misses;
  final int days;
  const LiveHitRate({required this.hits, required this.misses, required this.days});

  int get scored => hits + misses;
  double? get rate => scored == 0 ? null : hits / scored;
  String get label => rate == null ? '--' : '${(rate! * 100).toStringAsFixed(1)}%';
}

final liveHitRateProvider = FutureProvider.autoDispose<LiveHitRate>((ref) async {
  const days = 7;
  if (!Platform.isWindows) return const LiveHitRate(hits: 0, misses: 0, days: days);
  final since = DateTime.now().subtract(const Duration(days: days));
  // EF Core stores DateTime as 'yyyy-MM-dd HH:mm:ss.FFFFFFF' text, so a
  // string comparison against the same prefix format is correct.
  final sinceText = '${since.year.toString().padLeft(4, '0')}-'
      '${since.month.toString().padLeft(2, '0')}-${since.day.toString().padLeft(2, '0')} '
      '${since.hour.toString().padLeft(2, '0')}:${since.minute.toString().padLeft(2, '0')}:00';

  final candidates = [(await zariDataFile('zari.db')).path];
  for (final path in candidates) {
    if (!File(path).existsSync()) continue;
    Database? db;
    try {
      db = await openReadOnlyDatabase(path);
      final start = await db.rawQuery(
          "SELECT Value FROM AppSettings WHERE Key = 'hit_scoring_since'");
      final startText = start.isEmpty ? null : start.first['Value'] as String?;
      final rows = await db.rawQuery(
        'SELECT '
        'COALESCE(SUM(CASE WHEN WasCorrect = 1 THEN 1 ELSE 0 END), 0) AS hits, '
        'COALESCE(SUM(CASE WHEN WasCorrect = 0 THEN 1 ELSE 0 END), 0) AS misses '
        'FROM InferenceHistory WHERE PredictedAt >= ? AND PredictedAt >= ?',
        // No setting yet = engine not updated: count nothing rather than the old rule.
        [sinceText, startText ?? '9999'],
      );
      final r = rows.first;
      return LiveHitRate(
        hits: (r['hits'] as int?) ?? 0,
        misses: (r['misses'] as int?) ?? 0,
        days: days,
      );
    } catch (e) {
      debugPrint('[liveHitRateProvider] $path: $e');
    } finally {
      await db?.close();
    }
  }
  return const LiveHitRate(hits: 0, misses: 0, days: days);
});

// ══════════════════════════════════════════════════════════════
//  AppPrefsNotifier
// ══════════════════════════════════════════════════════════════
class AppPrefsNotifier extends AsyncNotifier<AppPrefs> {
  @override
  Future<AppPrefs> build() async {
    // Every change (and the first load) is published for the C# engine.
    listenSelf((_, next) {
      final p = next.value;
      if (p != null) publishBackendSettings(p);
    });
    return _load();
  }

  /// Writes the settings the background engine (ZariBackend) uses to
  /// Documents\ZARI_Data\zari_settings.json – it reloads the file when it
  /// changes. Written to the real Documents folder (zariDataDir), via temp
  /// file + rename.
  static AppPrefs? _lastPublished;

  /// Re-sends the settings after a change outside AppPrefs (safety thresholds,
  /// Green Mode, schedules) so the engine always has the current values.
  static Future<void> republish() async {
    final p = _lastPublished;
    if (p != null) await publishBackendSettings(p);
  }

  static Future<void> publishBackendSettings(AppPrefs p) async {
    _lastPublished = p;
    if (!Platform.isWindows) return;
    final extra = <String, Object>{};
    try {
      final db = DatabaseHelper.instance;
      final temp = double.tryParse(await db.getSetting('safety_temp_threshold') ?? '');
      final batt = double.tryParse(await db.getSetting('safety_battery_threshold') ?? '');
      extra['temp_threshold_c'] = temp ?? SafetySettings.defaultTempC;
      extra['battery_threshold_pct'] = batt ?? 20.0;
      final ram = double.tryParse(await db.getSetting(SafetySettingsNotifier.keyRam) ?? '');
      extra['ram_threshold_pct'] = ram ?? SafetySettings.defaultRamPct;
      extra['green_mode'] = GreenModeNotifier.isOn(await db.getSetting(GreenModeNotifier.key));
      extra['green_interval_s'] = GreenIntervalNotifier.parse(await db.getSetting(GreenIntervalNotifier.key));
      extra['schedules'] = [
        for (final r in await db.getAllSchedules())
          {
            'day': r.dayOfWeek,
            'start_minute': r.startTime.hour * 60 + r.startTime.minute,
            'end_minute': r.endTime.hour * 60 + r.endTime.minute,
            'enabled': r.isEnabled,
          }
      ];
    } catch (e) {
      debugPrint('[AppPrefs] Could not read safety / green / schedule settings: $e');
    }
    final json = jsonEncode({...backendSettingsJson(p), ...extra});
    try {
      // The folder the engine reads (created if the engine has not run yet).
      final dir = await zariDataDir();
      await dir.create(recursive: true);
      final tmp = File('${dir.path}\\zari_settings.json.tmp');
      await tmp.writeAsString(json, flush: true);
      await tmp.rename('${dir.path}\\zari_settings.json');
    } catch (e) {
      debugPrint('[AppPrefs] Could not publish backend settings: $e');
    }
  }

  /// Keys read by ZariBackend/PreloadPlanner.cs (PreloadSettings).
  @visibleForTesting
  static Map<String, Object> backendSettingsJson(AppPrefs p) => {
        'max_preload_apps': p.maxPreloadApps.clamp(1, 5),
        'app_preload_enabled': p.appPreloadingEnabled,
        'prediction_engine_enabled': p.predictionEngineEnabled,
        'min_confidence': p.minConfidence,
        'prediction_mode': p.predictionMode,
        'min_chance': p.minChance,
        'prelaunch_heavy_apps': p.prelaunchHeavyApps,
        'prediction_notifications': p.predictionNotifications,
        'trigger_boot': p.triggerBoot,
        'trigger_unlock': p.triggerUnlock,
        'trigger_audio': p.triggerAudio,
        'gaming_snooze_notifications': p.gamingSnooze,
        'gaming_keep_screen_on': p.gamingKeepScreenOn,
        'gaming_mode_auto': p.gamingModeAuto,
        'user_role': p.userRole,
        'pinned_apps': p.pinnedApps,
        'blacklisted_apps': p.blacklistedApps,
        'updated_at': DateTime.now().toIso8601String(),
      };

  // ── Load ──────────────────────────────────────────────────
  Future<AppPrefs> _load() async {
    final db = DatabaseHelper.instance;
    final List<String> pinned =
        _parseList(await db.getSetting(_kPinned));
    final List<String> blacklisted =
        _parseList(await db.getSetting(_kBlacklisted));

    final modelDateStr = await db.getSetting(_kModelDate);
    final modelAccStr  = await db.getSetting(_kModelAcc);
    final rowsStr      = await db.getSetting(_kDatasetRows);
    final versionStr   = await db.getSetting(_kModelVersion);
    final timeSavedStr = await db.getSetting(_kTimeSavedSec);
    final countStr     = await db.getSetting(_kPreloadCount);

    // General
    final startWinStr  = await db.getSetting(_kStartWithWindows);
    final runBgStr     = await db.getSetting(_kRunInBackground);
    final autoCloudStr = await db.getSetting(_kAutoCloudSync);

    // Prediction Engine
    final predEngStr   = await db.getSetting(_kPredEngineEnabled);
    final predFreqStr  = await db.getSetting(_kPredFrequency);
    final minConfStr   = await db.getSetting(_kMinConfidence);
    final modeStr      = await db.getSetting(_kPredictionMode);
    final minChanceStr = await db.getSetting(_kMinChance);
    final appPreStr    = await db.getSetting(_kAppPreloadEnabled);
    final maxPreStr    = await db.getSetting(_kMaxPreloadApps);
    final prelaunchStr = await db.getSetting(_kPrelaunchHeavy);
    final triggerBootStr = await db.getSetting(_kTriggerBoot);
    final triggerUnlockStr = await db.getSetting(_kTriggerUnlock);
    final triggerAudioStr = await db.getSetting(_kTriggerAudio);
    final gamingSnoozeStr = await db.getSetting(_kGamingSnooze);
    final gamingKeepScreenOnStr = await db.getSetting(_kGamingKeepScreenOn);
    final predNotifStr = await db.getSetting(_kPredNotifications);
    final userRoleStr  = await db.getSetting(_kUserRole);
    final gamingAutoStr = await db.getSetting(_kGamingModeAuto);

    // Green Mode
    final gRedBgStr    = await db.getSetting(_kGreenReduceBg);
    final gRedPreStr   = await db.getSetting(_kGreenReducePreload);
    final gAutoBatStr  = await db.getSetting(_kGreenAutoLowBattery);
    final gBatThresh   = await db.getSetting(_kGreenBatteryThresh);

    // Context & Data
    final ctxAwareStr  = await db.getSetting(_kContextAwareEnabled);
    final ctxLogStr    = await db.getSetting(_kContextLogEnabled);
    final appTrackStr  = await db.getSetting(_kAppTrackingEnabled);
    final storeCtxStr  = await db.getSetting(_kStoreContextHist);
    final retDaysStr   = await db.getSetting(_kDataRetentionDays);

    // Privacy
    final locProcStr   = await db.getSetting(_kLocalProcessOnly);
    final shareDiagStr = await db.getSetting(_kShareDiagnostic);

    // Appearance
    final accentStr    = await db.getSetting(_kAccentColor);
    final animStr      = await db.getSetting(_kAnimationsEnabled);

    // Auto-Retrain
    final autoRetrainStr    = await db.getSetting(_kAutoRetrainEnabled);
    final retrainFreqStr    = await db.getSetting(_kRetrainFreqDays);
    final modelSourceStr    = await db.getSetting(_kModelSource);

    DateTime? trainedAt = modelDateStr != null ? DateTime.tryParse(modelDateStr) : null;
    double?   accuracy  = modelAccStr  != null ? double.tryParse(modelAccStr)    : null;
    int?      rows      = rowsStr      != null ? int.tryParse(rowsStr)           : null;
    String    version   = versionStr   ?? '1.2.0';
    int       numClasses = 7;
    String?   modelType;
    double?   top3;
    List<double>? topK;
    double?   baseline;
    String?   split;

    if (Platform.isWindows) {
      final statusCandidates = [(await zariDataFile('training_status.json')).path];
      for (final p in statusCandidates) {
        final f = File(p);
        if (f.existsSync()) {
          try {
            final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
            if (json['trained_at'] != null) {
              trainedAt = DateTime.tryParse(json['trained_at'] as String) ?? trainedAt;
            }
            if (json['accuracy'] != null) {
              accuracy = (json['accuracy'] as num).toDouble();
            }
            if (json['dataset_rows'] != null) {
              rows = (json['dataset_rows'] as num).toInt();
            }
            if (json['version'] != null) {
              version = json['version'] as String;
            }
            if (json['num_classes'] != null) {
              numClasses = (json['num_classes'] as num).toInt();
            }
            if (json['model_type'] != null) {
              modelType = json['model_type'] as String;
            }
            final metrics = json['metrics'];
            if (metrics is Map<String, dynamic>) {
              split = metrics['split'] as String?;
              final rf = metrics['rf'];
              if (rf is Map && rf['top3'] is num) top3 = (rf['top3'] as num).toDouble();
              if (rf is Map && rf['top_k'] is List) {
                topK = [for (final v in rf['top_k'] as List) if (v is num) v.toDouble()];
              }
              final base = metrics['baseline_hour'];
              if (base is Map && base['top1'] is num) baseline = (base['top1'] as num).toDouble();
            }
            break;
          } catch (e) {
            debugPrint('[AppPrefs] Status json read warning: $e');
          }
        }
      }
    }

    // Null stays null: the UI shows '--' rather than a made-up accuracy.
    final ModelInfo info = ModelInfo(
      trainedAt:        trainedAt,
      accuracy:         accuracy,
      datasetRows:      rows,
      version:          version,
      numClasses:       numClasses,
      modelType:        modelType,
      top3Accuracy:     top3,
      topK:             topK,
      baselineAccuracy: baseline,
      splitMethod:      split,
    );

    double timeSaved = double.tryParse(timeSavedStr ?? '0.0') ?? 0.0;
    int count = int.tryParse(countStr ?? '0') ?? 0;

    // Initial fallback: only populate from historical inference records if never initialized
    if (timeSavedStr == null && countStr == null) {
      try {
        final localDb = await db.database;
        final successfulRes = await localDb.rawQuery('SELECT COUNT(*) as cnt FROM inference_history WHERE was_correct = 1');
        final successfulCount = (successfulRes.first['cnt'] as int?) ?? 0;
        if (successfulCount > 0) {
          count = successfulCount;
          timeSaved = count * 2.2;
          await db.setSetting(_kPreloadCount, count.toString());
          await db.setSetting(_kTimeSavedSec, timeSaved.toString());
        }
      } catch (_) {}
    }

    // Mutual exclusivity sanitization: an app cannot be both pinned and blacklisted
    final sanitizedPinned = pinned.where((p) => !AppNameMatcher.anyMatch(blacklisted, p)).toList();

    return AppPrefs(
      pinnedApps:              sanitizedPinned,
      blacklistedApps:         blacklisted,
      modelInfo:               info,
      timeSavedSeconds:        timeSaved,
      preloadCount:            count,
      startWithWindows:        startWinStr != null ? startWinStr == 'true' : true,
      runInBackground:         runBgStr != null ? runBgStr == 'true' : true,
      autoCloudSync:           autoCloudStr != null ? autoCloudStr == 'true' : true,
      predictionEngineEnabled: predEngStr != null ? predEngStr == 'true' : true,
      predictionFrequency:     predFreqStr ?? 'balanced',
      minConfidence:           minConfStr != null ? (double.tryParse(minConfStr) ?? 0.85) : 0.85,
      predictionMode:          modeStr == 'strict' ? 'strict' : 'smart',
      minChance:               (double.tryParse(minChanceStr ?? '') ?? 0.10).clamp(0.05, 0.50),
      appPreloadingEnabled:    appPreStr != null ? appPreStr == 'true' : true,
      maxPreloadApps:          int.tryParse(maxPreStr ?? '') ?? 5,
      prelaunchHeavyApps:      prelaunchStr != 'false',   // default on (2026-11-13)
      triggerBoot: triggerBootStr != 'false',
      triggerUnlock: triggerUnlockStr != 'false',
      triggerAudio: triggerAudioStr != 'false',
      gamingSnooze: gamingSnoozeStr != 'false',
      gamingKeepScreenOn: gamingKeepScreenOnStr != 'false',
      predictionNotifications: predNotifStr != null ? predNotifStr == 'true' : true,
      userRole:                UserClass.parse(userRoleStr).id,
      gamingModeAuto:          gamingAutoStr != 'false',
      greenReduceBg:           gRedBgStr != null ? gRedBgStr == 'true' : true,
      greenReducePreload:      gRedPreStr != null ? gRedPreStr == 'true' : true,
      greenAutoLowBattery:     gAutoBatStr != null ? gAutoBatStr == 'true' : true,
      greenBatteryThreshold:   gBatThresh != null ? (int.tryParse(gBatThresh) ?? 20) : 20,
      contextAwarenessEnabled: ctxAwareStr != null ? ctxAwareStr == 'true' : true,
      contextLoggingEnabled:   ctxLogStr != null ? ctxLogStr == 'true' : true,
      appTrackingEnabled:      appTrackStr != null ? appTrackStr == 'true' : true,
      storeContextHistory:     storeCtxStr != null ? storeCtxStr == 'true' : true,
      dataRetentionDays:       retDaysStr != null ? (int.tryParse(retDaysStr) ?? 30) : 30,
      localProcessingOnly:     locProcStr != null ? locProcStr == 'true' : false,
      shareDiagnosticData:     shareDiagStr != null ? shareDiagStr == 'true' : false,
      accentColor:             accentStr ?? 'cyan',
      animationsEnabled:       animStr != null ? animStr == 'true' : true,
      autoRetrainEnabled:      autoRetrainStr != null ? autoRetrainStr == 'true' : true,
      retrainFrequencyDays:    retrainFreqStr != null ? (int.tryParse(retrainFreqStr) ?? 7) : 7,
      modelSource:             modelSourceStr ?? 'personal',
    );
  }

  /// Applies [c]'s presets (Settings can still change each one afterwards) and publishes them.
  Future<void> applyUserClass(UserClass c) async {
    final p = (state.value ?? const AppPrefs()).withUserClass(c);
    await ref.read(safetySettingsProvider.notifier).setRamThreshold(c.ramThresholdPct);
    await updateSetting(
      userRole: p.userRole,
      predictionMode: p.predictionMode,
      minChance: p.minChance,
      minConfidence: p.minConfidence,
      maxPreloadApps: p.maxPreloadApps,
      prelaunchHeavyApps: p.prelaunchHeavyApps,
      gamingModeAuto: p.gamingModeAuto,
    );
  }

  // ── Generic Setting Updater ────────────────────────────────
  Future<void> updateSetting({
    bool?   startWithWindows,
    bool?   runInBackground,
    bool?   autoCloudSync,
    bool?   predictionEngineEnabled,
    String? predictionFrequency,
    double? minConfidence,
    String? predictionMode,
    double? minChance,
    bool?   appPreloadingEnabled,
    int?    maxPreloadApps,
    bool?   prelaunchHeavyApps,
    bool?   triggerBoot,
    bool?   triggerUnlock,
    bool?   triggerAudio,
    bool?   gamingSnooze,
    bool?   gamingKeepScreenOn,
    bool?   predictionNotifications,
    String? userRole,
    bool?   gamingModeAuto,
    bool?   greenReduceBg,
    bool?   greenReducePreload,
    bool?   greenAutoLowBattery,
    int?    greenBatteryThreshold,
    bool?   contextAwarenessEnabled,
    bool?   contextLoggingEnabled,
    bool?   appTrackingEnabled,
    bool?   storeContextHistory,
    int?    dataRetentionDays,
    bool?   localProcessingOnly,
    bool?   shareDiagnosticData,
    String? accentColor,
    bool?   animationsEnabled,
    bool?   autoRetrainEnabled,
    int?    retrainFrequencyDays,
    String? modelSource,
  }) async {
    final current = state.value ?? const AppPrefs();
    final db = DatabaseHelper.instance;

    if (startWithWindows != null) {
      await db.setSetting(_kStartWithWindows, startWithWindows.toString());
    }
    if (runInBackground != null) {
      await db.setSetting(_kRunInBackground, runInBackground.toString());
    }
    if (autoCloudSync != null) {
      await db.setSetting(_kAutoCloudSync, autoCloudSync.toString());
    }
    if (predictionEngineEnabled != null) {
      await db.setSetting(_kPredEngineEnabled, predictionEngineEnabled.toString());
    }
    if (predictionFrequency != null) {
      await db.setSetting(_kPredFrequency, predictionFrequency);
    }
    if (minConfidence != null) {
      await db.setSetting(_kMinConfidence, minConfidence.toString());
    }
    if (predictionMode != null) await db.setSetting(_kPredictionMode, predictionMode);
    if (minChance != null) await db.setSetting(_kMinChance, minChance.toString());
    if (appPreloadingEnabled != null) {
      await db.setSetting(_kAppPreloadEnabled, appPreloadingEnabled.toString());
    }
    if (maxPreloadApps != null) {
      await db.setSetting(_kMaxPreloadApps, maxPreloadApps.toString());
    }
    if (prelaunchHeavyApps != null) {
      await db.setSetting(_kPrelaunchHeavy, prelaunchHeavyApps.toString());
    }
    if (triggerBoot != null) await db.setSetting(_kTriggerBoot, triggerBoot.toString());
    if (triggerUnlock != null) await db.setSetting(_kTriggerUnlock, triggerUnlock.toString());
    if (triggerAudio != null) await db.setSetting(_kTriggerAudio, triggerAudio.toString());
    if (gamingSnooze != null) await db.setSetting(_kGamingSnooze, gamingSnooze.toString());
    if (gamingKeepScreenOn != null) await db.setSetting(_kGamingKeepScreenOn, gamingKeepScreenOn.toString());
    if (predictionNotifications != null) {
      await db.setSetting(_kPredNotifications, predictionNotifications.toString());
    }
    if (userRole != null) await db.setSetting(_kUserRole, userRole);
    if (gamingModeAuto != null) await db.setSetting(_kGamingModeAuto, gamingModeAuto.toString());
    if (greenReduceBg != null) {
      await db.setSetting(_kGreenReduceBg, greenReduceBg.toString());
    }
    if (greenReducePreload != null) {
      await db.setSetting(_kGreenReducePreload, greenReducePreload.toString());
    }
    if (greenAutoLowBattery != null) {
      await db.setSetting(_kGreenAutoLowBattery, greenAutoLowBattery.toString());
    }
    if (greenBatteryThreshold != null) {
      await db.setSetting(_kGreenBatteryThresh, greenBatteryThreshold.toString());
    }
    if (contextAwarenessEnabled != null) {
      await db.setSetting(_kContextAwareEnabled, contextAwarenessEnabled.toString());
    }
    if (contextLoggingEnabled != null) {
      await db.setSetting(_kContextLogEnabled, contextLoggingEnabled.toString());
    }
    if (appTrackingEnabled != null) {
      await db.setSetting(_kAppTrackingEnabled, appTrackingEnabled.toString());
    }
    if (storeContextHistory != null) {
      await db.setSetting(_kStoreContextHist, storeContextHistory.toString());
    }
    if (dataRetentionDays != null) {
      await db.setSetting(_kDataRetentionDays, dataRetentionDays.toString());
    }
    if (localProcessingOnly != null) {
      await db.setSetting(_kLocalProcessOnly, localProcessingOnly.toString());
    }
    if (shareDiagnosticData != null) {
      await db.setSetting(_kShareDiagnostic, shareDiagnosticData.toString());
    }
    if (accentColor != null) {
      await db.setSetting(_kAccentColor, accentColor);
    }
    if (animationsEnabled != null) {
      await db.setSetting(_kAnimationsEnabled, animationsEnabled.toString());
    }
    if (autoRetrainEnabled != null) {
      await db.setSetting(_kAutoRetrainEnabled, autoRetrainEnabled.toString());
    }
    if (retrainFrequencyDays != null) {
      await db.setSetting(_kRetrainFreqDays, retrainFrequencyDays.toString());
    }
    if (modelSource != null) {
      await db.setSetting(_kModelSource, modelSource);
    }

    state = AsyncData(current.copyWith(
      startWithWindows:        startWithWindows,
      runInBackground:         runInBackground,
      autoCloudSync:           autoCloudSync,
      predictionEngineEnabled: predictionEngineEnabled,
      predictionFrequency:     predictionFrequency,
      minConfidence:           minConfidence,
      predictionMode:          predictionMode,
      minChance:               minChance,
      appPreloadingEnabled:    appPreloadingEnabled,
      maxPreloadApps:          maxPreloadApps,
      prelaunchHeavyApps:      prelaunchHeavyApps,
      triggerBoot: triggerBoot,
      triggerUnlock: triggerUnlock,
      triggerAudio: triggerAudio,
      gamingSnooze: gamingSnooze,
      gamingKeepScreenOn: gamingKeepScreenOn,
      predictionNotifications: predictionNotifications,
      userRole:                userRole,
      gamingModeAuto:          gamingModeAuto,
      greenReduceBg:           greenReduceBg,
      greenReducePreload:      greenReducePreload,
      greenAutoLowBattery:     greenAutoLowBattery,
      greenBatteryThreshold:   greenBatteryThreshold,
      contextAwarenessEnabled: contextAwarenessEnabled,
      contextLoggingEnabled:   contextLoggingEnabled,
      appTrackingEnabled:      appTrackingEnabled,
      storeContextHistory:     storeContextHistory,
      dataRetentionDays:       dataRetentionDays,
      localProcessingOnly:     localProcessingOnly,
      shareDiagnosticData:     shareDiagnosticData,
      accentColor:             accentColor,
      animationsEnabled:       animationsEnabled,
      autoRetrainEnabled:      autoRetrainEnabled,
      retrainFrequencyDays:    retrainFrequencyDays,
      modelSource:             modelSource,
    ));
  }

  // ── Time saved telemetry ──────────────────────────────────
  Future<void> recordPreloadSaved({double seconds = 1.8}) async {
    final current = state.value ?? const AppPrefs();
    final newTime = current.timeSavedSeconds + seconds;
    final newCount = current.preloadCount + 1;

    final db = DatabaseHelper.instance;
    await db.setSetting(_kTimeSavedSec, newTime.toString());
    await db.setSetting(_kPreloadCount, newCount.toString());

    state = AsyncData(current.copyWith(
      timeSavedSeconds: newTime,
      preloadCount: newCount,
    ));
  }

  // ── Pinned apps ───────────────────────────────────────────
  Future<void> addPinned(String appName) async {
    final current = state.value ?? const AppPrefs();
    // Exclude from blacklisted (mutual exclusivity)
    final updatedBlack = current.blacklistedApps
        .where((a) => !AppNameMatcher.sameApp(a, appName))
        .toList();
    final updatedPinned = [
      ...current.pinnedApps.where((a) => !AppNameMatcher.sameApp(a, appName)),
      appName,
    ];
    await _saveList(_kPinned, updatedPinned);
    await _saveList(_kBlacklisted, updatedBlack);
    state = AsyncData(current.copyWith(
      pinnedApps: updatedPinned,
      blacklistedApps: updatedBlack,
    ));
  }

  Future<void> removePinned(String appName) async {
    final current = state.value ?? const AppPrefs();
    final updated = current.pinnedApps.where((a) => !AppNameMatcher.sameApp(a, appName)).toList();
    await _saveList(_kPinned, updated);
    state = AsyncData(current.copyWith(pinnedApps: updated));
  }

  // ── Blacklisted apps ──────────────────────────────────────
  Future<void> addBlacklisted(String appName) async {
    final current = state.value ?? const AppPrefs();
    // Exclude from pinned (mutual exclusivity)
    final updatedPinned = current.pinnedApps
        .where((a) => !AppNameMatcher.sameApp(a, appName))
        .toList();
    final updatedBlack = [
      ...current.blacklistedApps.where((a) => !AppNameMatcher.sameApp(a, appName)),
      appName,
    ];
    await _saveList(_kBlacklisted, updatedBlack);
    await _saveList(_kPinned, updatedPinned);
    state = AsyncData(current.copyWith(
      blacklistedApps: updatedBlack,
      pinnedApps:      updatedPinned,
    ));
  }

  Future<void> removeBlacklisted(String appName) async {
    final current = state.value ?? const AppPrefs();
    final updated = current.blacklistedApps.where((a) => !AppNameMatcher.sameApp(a, appName)).toList();
    await _saveList(_kBlacklisted, updated);
    state = AsyncData(current.copyWith(blacklistedApps: updated));
  }

  // ── Model info (written by training script/C# backend) ────
  Future<void> updateModelInfo({
    DateTime? trainedAt,
    double?   accuracy,
    int?      datasetRows,
    String?   version,
  }) async {
    final db = DatabaseHelper.instance;
    if (trainedAt   != null) await db.setSetting(_kModelDate,    trainedAt.toIso8601String());
    if (accuracy    != null) await db.setSetting(_kModelAcc,     accuracy.toString());
    if (datasetRows != null) await db.setSetting(_kDatasetRows,  datasetRows.toString());
    if (version     != null) await db.setSetting(_kModelVersion, version);
    state = AsyncData(await _load());
  }

  // ── Helpers ───────────────────────────────────────────────
  List<String> _parseList(String? json) {
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is List) return decoded.cast<String>();
    } catch (_) {}
    return [];
  }

  Future<void> _saveList(String key, List<String> list) async {
    await DatabaseHelper.instance.setSetting(key, jsonEncode(list));
  }

  // ── Refresh ModelInfo from training_status.json ───────────────
  /// Called by settings_screen.dart after "Train Model Now" finishes.
  /// Reads the JSON written by auto_retrain_service.py and pushes
  /// the new accuracy, dataset size, and timestamp into SQLite + state.
  Future<void> refreshModelInfo() async {
    try {
      final candidates = [(await zariDataFile('training_status.json')).path];
      for (final path in candidates) {
        final f = File(path);
        if (await f.exists()) {
          final raw  = await f.readAsString();
          final json = jsonDecode(raw) as Map<String, dynamic>;

          final accuracy  = (json['accuracy']     as num?)?.toDouble();
          final rows      = (json['dataset_rows']  as num?)?.toInt();
          final trainedAt = json['trained_at']     as String?;
          final version   = json['version']        as String?;

          await updateModelInfo(
            accuracy:    accuracy,
            datasetRows: rows,
            trainedAt:   trainedAt != null ? DateTime.tryParse(trainedAt) : null,
            version:     version,
          );
          break;
        }
      }
    } catch (_) {
      // Non-fatal: UI keeps old values if file is missing or malformed
    }
  }
}
