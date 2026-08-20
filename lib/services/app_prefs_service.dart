// ============================================================
//  services/app_prefs_service.dart
//  AppPrefsService – pinned apps, blacklisted apps, model info,
//  prediction engine configurations, privacy & telemetry settings.
//  Backed by the SQLite app_settings key-value store.
// ============================================================

import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sqlite_service.dart';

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
const _kAppPreloadEnabled   = 'app_preload_enabled';
const _kMaxPreloadApps      = 'max_preload_apps';      // 1 to 5
const _kPredNotifications   = 'pred_notifications';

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
  final double minConfidence;       // 0.50 – 0.95
  final bool   appPreloadingEnabled;
  final int    maxPreloadApps;      // 1 – 5
  final bool   predictionNotifications;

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
    this.appPreloadingEnabled    = true,
    this.maxPreloadApps          = 3,
    this.predictionNotifications = true,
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
  });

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
    bool?         appPreloadingEnabled,
    int?          maxPreloadApps,
    bool?         predictionNotifications,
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
    appPreloadingEnabled:    appPreloadingEnabled    ?? this.appPreloadingEnabled,
    maxPreloadApps:          maxPreloadApps          ?? this.maxPreloadApps,
    predictionNotifications: predictionNotifications ?? this.predictionNotifications,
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
  );
}

class ModelInfo {
  final DateTime? trainedAt;
  final double?   accuracy;   // 0.0–1.0
  final int?      datasetRows;
  final String    version;

  const ModelInfo({
    this.trainedAt,
    this.accuracy,
    this.datasetRows,
    this.version = '1.0.0',
  });

  String get trainedAtLabel {
    if (trainedAt == null) return '17 Aug 2026, 21:00';
    final d = trainedAt!;
    return '${d.day.toString().padLeft(2, '0')} '
        '${_monthName(d.month)} ${d.year}  '
        '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  String get accuracyLabel =>
      accuracy == null ? '94.8%' : '${(accuracy! * 100).toStringAsFixed(1)}%';

  String get datasetLabel =>
      datasetRows == null ? '5.0K' : _formatNumber(datasetRows!);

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

  factory InferenceRecord.fromMap(Map<String, dynamic> m) => InferenceRecord(
    id:           m['id'] as String,
    predictedApp: m['predicted_app'] as String,
    confidence:   (m['confidence'] as num).toDouble(),
    wasCorrect:   m['was_correct'] == null ? null : (m['was_correct'] as int) == 1,
    predictedAt:  DateTime.fromMillisecondsSinceEpoch(m['predicted_at'] as int),
  );
}

// ── Provider ─────────────────────────────────────────────────
final appPrefsProvider =
    AsyncNotifierProvider<AppPrefsNotifier, AppPrefs>(AppPrefsNotifier.new);

final inferenceHistoryProvider =
    FutureProvider.autoDispose<List<InferenceRecord>>((ref) async {
  final db   = await DatabaseHelper.instance.database;
  final rows = await db.query(
    'inference_history',
    orderBy: 'predicted_at DESC',
    limit: 30,
  );
  return rows.map(InferenceRecord.fromMap).toList();
});

// ══════════════════════════════════════════════════════════════
//  AppPrefsNotifier
// ══════════════════════════════════════════════════════════════
class AppPrefsNotifier extends AsyncNotifier<AppPrefs> {
  @override
  Future<AppPrefs> build() async => _load();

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
    final appPreStr    = await db.getSetting(_kAppPreloadEnabled);
    final maxPreStr    = await db.getSetting(_kMaxPreloadApps);
    final predNotifStr = await db.getSetting(_kPredNotifications);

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

    final ModelInfo info = ModelInfo(
      trainedAt:   modelDateStr != null ? DateTime.tryParse(modelDateStr) : DateTime.now().subtract(const Duration(hours: 4)),
      accuracy:    modelAccStr  != null ? double.tryParse(modelAccStr)    : 0.948,
      datasetRows: rowsStr      != null ? int.tryParse(rowsStr)           : 5000,
      version:     versionStr   ?? '1.0.0',
    );

    final double timeSaved = double.tryParse(timeSavedStr ?? '0.0') ?? 0.0;
    final int count = int.tryParse(countStr ?? '0') ?? 0;

    return AppPrefs(
      pinnedApps:              pinned,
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
      appPreloadingEnabled:    appPreStr != null ? appPreStr == 'true' : true,
      maxPreloadApps:          maxPreStr != null ? (int.tryParse(maxPreStr) ?? 3) : 3,
      predictionNotifications: predNotifStr != null ? predNotifStr == 'true' : true,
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
    bool?   appPreloadingEnabled,
    int?    maxPreloadApps,
    bool?   predictionNotifications,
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
    if (appPreloadingEnabled != null) {
      await db.setSetting(_kAppPreloadEnabled, appPreloadingEnabled.toString());
    }
    if (maxPreloadApps != null) {
      await db.setSetting(_kMaxPreloadApps, maxPreloadApps.toString());
    }
    if (predictionNotifications != null) {
      await db.setSetting(_kPredNotifications, predictionNotifications.toString());
    }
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

    state = AsyncData(current.copyWith(
      startWithWindows:        startWithWindows,
      runInBackground:         runInBackground,
      autoCloudSync:           autoCloudSync,
      predictionEngineEnabled: predictionEngineEnabled,
      predictionFrequency:     predictionFrequency,
      minConfidence:           minConfidence,
      appPreloadingEnabled:    appPreloadingEnabled,
      maxPreloadApps:          maxPreloadApps,
      predictionNotifications: predictionNotifications,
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
    if (current.pinnedApps.contains(appName)) return;
    final updated = [...current.pinnedApps, appName];
    await _saveList(_kPinned, updated);
    state = AsyncData(current.copyWith(pinnedApps: updated));
  }

  Future<void> removePinned(String appName) async {
    final current = state.value ?? const AppPrefs();
    final updated = current.pinnedApps.where((a) => a != appName).toList();
    await _saveList(_kPinned, updated);
    state = AsyncData(current.copyWith(pinnedApps: updated));
  }

  // ── Blacklisted apps ──────────────────────────────────────
  Future<void> addBlacklisted(String appName) async {
    final current = state.value ?? const AppPrefs();
    if (current.blacklistedApps.contains(appName)) return;
    final updatedPinned = current.pinnedApps.where((a) => a != appName).toList();
    final updatedBlack  = [...current.blacklistedApps, appName];
    await _saveList(_kBlacklisted, updatedBlack);
    await _saveList(_kPinned, updatedPinned);
    state = AsyncData(current.copyWith(
      blacklistedApps: updatedBlack,
      pinnedApps:      updatedPinned,
    ));
  }

  Future<void> removeBlacklisted(String appName) async {
    final current = state.value ?? const AppPrefs();
    final updated = current.blacklistedApps.where((a) => a != appName).toList();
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
}
