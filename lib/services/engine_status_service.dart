// ============================================================
//  services/engine_status_service.dart
//  Reads Documents\ZARI_Data\engine_status.json, written every tick by
//  the background engine (ZariBackend/EngineStatus.cs). This is how the
//  app shows what the engine is really doing: the pipeline (prediction →
//  preload → launch, FR7.1), the real CPU temperature, "RAM Managed"
//  (FR2.1), the live hit rate, forest-vs-network health and location.
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'zari_data_dir.dart';

class EnginePreload {
  final String app, source, state;
  final double probability;
  final String? detail;
  const EnginePreload({required this.app, required this.source, required this.state, required this.probability, this.detail});
}

class EngineStatus {
  final DateTime updatedAt;
  final double pollSeconds;
  final bool greenMode;
  final double? engineCpuPercent;
  final String? activeApp;
  final String? blocked;
  final bool safetyOk;
  final String? safetyReason;
  final double? cpuTempC;
  final double tempThresholdC;
  final double? batteryPct;
  final String? predictedApp;
  final double? confidence;
  final String? model;
  final String? verifierApp;
  final bool verifierAgreed;
  final List<(String, double)> top;   // model ranking (app, probability), best first
  final List<EnginePreload> preloads;
  final double warmedMbToday, freedMbToday;
  final int zombiesToday;
  final int hits, misses;
  final double? hitRate;
  final String primaryModel;
  final String? locationStatus;
  final String? audioDevice;
  final bool headphones;
  final String? game;
  final List<String> unavailableApps;

  const EngineStatus({
    required this.updatedAt,
    required this.pollSeconds,
    required this.greenMode,
    this.engineCpuPercent,
    this.activeApp,
    this.blocked,
    required this.safetyOk,
    this.safetyReason,
    this.cpuTempC,
    required this.tempThresholdC,
    this.batteryPct,
    this.predictedApp,
    this.confidence,
    this.model,
    this.verifierApp,
    required this.verifierAgreed,
    this.top = const [],
    required this.preloads,
    required this.warmedMbToday,
    required this.freedMbToday,
    required this.zombiesToday,
    required this.hits,
    required this.misses,
    this.hitRate,
    required this.primaryModel,
    this.locationStatus,
    this.audioDevice,
    required this.headphones,
    this.game,
    required this.unavailableApps,
  });

  /// The engine writes every 3 s (15 s in Green Mode); older than 60 s = not running.
  bool get isLive => DateTime.now().difference(updatedAt) < const Duration(seconds: 60);

  double get ramManagedMb => warmedMbToday + freedMbToday;

  static double? _d(Object? v) => v is num ? v.toDouble() : null;

  factory EngineStatus.fromJson(Map<String, dynamic> j) {
    final safety = (j['safety'] as Map?)?.cast<String, dynamic>() ?? const {};
    final pred = (j['prediction'] as Map?)?.cast<String, dynamic>();
    final ram = (j['ram_managed_today'] as Map?)?.cast<String, dynamic>() ?? const {};
    final hit = (j['hit_rate_7d'] as Map?)?.cast<String, dynamic>() ?? const {};
    final health = (j['model_health'] as Map?)?.cast<String, dynamic>() ?? const {};
    final loc = (j['location'] as Map?)?.cast<String, dynamic>();
    final audio = (j['audio'] as Map?)?.cast<String, dynamic>();
    final inst = (j['installed'] as Map?)?.cast<String, dynamic>() ?? const {};
    return EngineStatus(
      // The engine writes UTC ("...Z"); screens show it as local time.
      updatedAt: DateTime.tryParse(j['updated_at'] as String? ?? '')?.toLocal() ?? DateTime.fromMillisecondsSinceEpoch(0),
      pollSeconds: _d(j['poll_seconds']) ?? 3,
      greenMode: j['green_mode'] == true,
      engineCpuPercent: _d(j['engine_cpu_percent']),
      activeApp: j['active_app'] as String?,
      blocked: j['blocked'] as String?,
      safetyOk: safety['ok'] != false,
      safetyReason: safety['reason'] as String?,
      cpuTempC: _d(safety['cpu_temp_c']),
      tempThresholdC: _d(safety['temp_threshold_c']) ?? 75,
      batteryPct: _d(safety['battery_pct']),
      predictedApp: pred?['app'] as String?,
      confidence: _d(pred?['confidence']),
      model: pred?['model'] as String?,
      verifierApp: pred?['verifier'] as String?,
      verifierAgreed: pred?['agreed'] == true,
      top: [
        for (final t in (pred?['top'] as List? ?? const []))
          if (t is Map && t['app'] is String) (t['app'] as String, _d(t['p']) ?? 0),
      ],
      preloads: [
        for (final p in (j['preloads'] as List? ?? const []))
          EnginePreload(
            app: (p as Map)['app'] as String? ?? '',
            source: p['source'] as String? ?? 'model',
            state: p['state'] as String? ?? 'planned',
            probability: _d(p['probability']) ?? 0,
            detail: p['detail'] as String?,
          ),
      ],
      warmedMbToday: _d(ram['warmed_mb']) ?? 0,
      freedMbToday: _d(ram['freed_mb']) ?? 0,
      zombiesToday: (ram['zombies_killed'] as num?)?.toInt() ?? 0,
      hits: (hit['hits'] as num?)?.toInt() ?? 0,
      misses: (hit['misses'] as num?)?.toInt() ?? 0,
      hitRate: _d(hit['rate']),
      primaryModel: health['primary'] as String? ?? 'forest',
      locationStatus: loc?['status'] as String?,
      audioDevice: audio?['device'] as String?,
      headphones: audio?['headphones'] == true,
      game: j['game'] as String?,
      unavailableApps: [for (final a in (inst['unavailable'] as List? ?? const [])) '$a'],
    );
  }
}

class EngineStatusService {
  /// Latest engine status, or null if the engine has never written one.
  static Future<EngineStatus?> read() async {
    if (!Platform.isWindows) return null;
    try {
      final f = await zariDataFile('engine_status.json');
      if (!await f.exists()) return null;
      return EngineStatus.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('[EngineStatus] read failed: $e');   // mid-write or locked: next poll retries
      return null;
    }
  }
}

/// Polls the engine status every 3 s (the engine's own tick).
final engineStatusProvider = StreamProvider<EngineStatus?>((ref) async* {
  yield await EngineStatusService.read();
  yield* Stream.periodic(const Duration(seconds: 3)).asyncMap((_) => EngineStatusService.read());
});
