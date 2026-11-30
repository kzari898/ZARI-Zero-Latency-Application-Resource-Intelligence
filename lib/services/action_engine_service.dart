// ============================================================
//  services/action_engine_service.dart – Module 7 (FE-1, FE-2)
//  Executes Win32 CREATE_SUSPENDED pre-load commands for predicted & pinned apps,
//  tracks active preloads in RAM, and verifies 7-minute launch correctness.
// ============================================================

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_launcher_service.dart';
import 'app_name_matcher.dart';
import 'app_prefs_service.dart';
import 'green_mode_service.dart';
import 'schedule_service.dart';
import 'sqlite_service.dart';
import 'system_monitor.dart';

enum PreloadStatus {
  waiting,  // Preloaded in memory, waiting for user to launch within 7m
  launched, // User opened the app within 7m (Confirmed / Green)
  expired,  // 7 minutes passed without launch (Missed / Red)
}

class PreloadedAppItem {
  final String appName;
  final bool isPinned;
  final double confidence;
  final DateTime preloadedAt;
  final PreloadStatus status;
  final String? recordId;
  final double estimatedTimeSaved;

  const PreloadedAppItem({
    required this.appName,
    this.isPinned = false,
    required this.confidence,
    required this.preloadedAt,
    this.status = PreloadStatus.waiting,
    this.recordId,
    this.estimatedTimeSaved = 2.0,
  });

  PreloadedAppItem copyWith({
    PreloadStatus? status,
    String? recordId,
  }) {
    return PreloadedAppItem(
      appName: appName,
      isPinned: isPinned,
      confidence: confidence,
      preloadedAt: preloadedAt,
      status: status ?? this.status,
      recordId: recordId ?? this.recordId,
      estimatedTimeSaved: estimatedTimeSaved,
    );
  }
}

class ActionEngineState {
  final bool isPreloading;
  final String? lastPreloadedApp;
  final DateTime? lastPreloadTime;
  final List<String> preloadedAppsHistory;
  final Map<String, PreloadedAppItem> activePreloads;

  const ActionEngineState({
    this.isPreloading = false,
    this.lastPreloadedApp,
    this.lastPreloadTime,
    this.preloadedAppsHistory = const [],
    this.activePreloads = const {},
  });

  ActionEngineState copyWith({
    bool? isPreloading,
    String? lastPreloadedApp,
    DateTime? lastPreloadTime,
    List<String>? preloadedAppsHistory,
    Map<String, PreloadedAppItem>? activePreloads,
  }) {
    return ActionEngineState(
      isPreloading: isPreloading ?? this.isPreloading,
      lastPreloadedApp: lastPreloadedApp ?? this.lastPreloadedApp,
      lastPreloadTime: lastPreloadTime ?? this.lastPreloadTime,
      preloadedAppsHistory:
          preloadedAppsHistory ?? this.preloadedAppsHistory,
      activePreloads: activePreloads ?? this.activePreloads,
    );
  }
}

final actionEngineProvider =
    NotifierProvider<ActionEngineNotifier, ActionEngineState>(
  ActionEngineNotifier.new,
);

class ActionEngineNotifier extends Notifier<ActionEngineState> {
  static const MethodChannel _channel =
      MethodChannel('com.zari.app/system_monitor');

  static const Duration _evalWindow = Duration(minutes: 7);
  static const Duration _pollEvery  = Duration(seconds: 4);

  final Map<String, Timer> _evalTimers = {};
  final Map<String, DateTime> _expiredCooldowns = {};

  @override
  ActionEngineState build() {
    ref.onDispose(() {
      for (final t in _evalTimers.values) {
        t.cancel();
      }
      _evalTimers.clear();
      _expiredCooldowns.clear();
    });
    return const ActionEngineState();
  }

  /// Checks if an app is currently in cooldown after expiring unopened
  bool isAppInCooldown(String appName, {Duration duration = const Duration(minutes: 20)}) {
    final canon = AppNameMatcher.canonical(appName);
    final expiry = _expiredCooldowns[canon];
    if (expiry == null) return false;
    if (DateTime.now().difference(expiry) > duration) {
      _expiredCooldowns.remove(canon);
      return false;
    }
    return true;
  }

  /// Manually clears a cooldown if user opened or explicitly pinned the app
  void clearCooldown(String appName) {
    _expiredCooldowns.remove(AppNameMatcher.canonical(appName));
  }

  /// Clears active preloads that have finished (launched or expired) while preserving waiting timers
  void clearActivePreloads() {
    _evalTimers.removeWhere((app, timer) {
      final item = state.activePreloads[app];
      if (item == null || item.status != PreloadStatus.waiting) {
        timer.cancel();
        return true;
      }
      return false;
    });
    final waiting = Map<String, PreloadedAppItem>.from(state.activePreloads)
      ..removeWhere((k, v) => v.status != PreloadStatus.waiting);
    state = state.copyWith(activePreloads: waiting);
  }

  /// Executes preloading with CREATE_SUSPENDED guard checks
  Future<bool> executePreload(
    String appName, {
    bool isPinned = false,
    double confidence = 0.85,
    String? recordId,
  }) async {
    // 0. Guard: Settings module (prediction engine / preloading toggles)
    final settings = ref.read(appPrefsProvider).value;
    if (settings != null &&
        (!settings.predictionEngineEnabled || !settings.appPreloadingEnabled)) {
      debugPrint('[ActionEngine] ⚙️ Preload skipped – disabled in Settings.');
      return false;
    }
    // 1. Guard: Green Mode (silence when user is saving energy)
    final isGreen = ref.read(greenModeProvider);
    if (isGreen) {
      debugPrint('[ActionEngine] 🌿 Preload & notifications suppressed – Green Mode active.');
      return false;
    }

    // 2. Guard: Schedule block (completely silences predictions & notifications during blocked hours)
    final isBlocked = ref.read(scheduleProvider.notifier).isBlockedNow();
    if (isBlocked) {
      debugPrint('[ActionEngine] 🕐 Preload & notifications suppressed – Schedule block active.');
      return false;
    }

    // 3. Guard: Safety guard (temp / battery). RAM is handled in 4, after the cleanup.
    final monitor = ref.read(systemMonitorProvider);
    final safety = monitor.safetyState;
    if (safety.isBlocked && safety.reason != SafetyReason.ram) {
      debugPrint('[ActionEngine] 🛡️ Preload suppressed – ${safety.message}');
      return false;
    }

    // 4. Guard: RAM Threshold & Auto Zombie Cleaning
    final ram = monitor.ramMetrics;
    if (ram != null && ram.usagePercent >= 75.0) {
      debugPrint('[ActionEngine] ⚠️ RAM usage at ${ram.usagePercent.toStringAsFixed(1)}% (>=75%). Auto-cleaning zombies and trimming standby memory...');
      final zombies = monitor.zombieProcesses;
      for (final z in zombies) {
        await ref.read(systemMonitorProvider.notifier).terminateProcess(z.pid);
      }
      await ref.read(systemMonitorProvider.notifier).clearStandbyRam();

    }
    // Still at or over the RAM limit (Safety screen, 80% by default): predictions are paused, no preload, no toast.
    final ramNow = ref.read(systemMonitorProvider).ramMetrics?.usagePercent;
    if (ramNow != null && ramNow >= safety.ramThreshold) {
      debugPrint('[ActionEngine] 🛡️ Paused – RAM ${ramNow.toStringAsFixed(1)}% ≥ ${safety.ramThreshold.toStringAsFixed(0)}%.');
      return false;
    }

    // 5. Guard: Blacklisted apps (strictly 100% blocked)
    final prefs = ref.read(appPrefsProvider).value;
    if (AppNameMatcher.anyMatch(prefs?.blacklistedApps ?? [], appName)) {
      debugPrint('[ActionEngine] 🚫 Preload skipped – App is blacklisted: $appName');
      return false;
    }

    // 6. Guard: Already open & running apps (never preload an app that is already open)
    if (_isAppRunning(appName)) {
      debugPrint('[ActionEngine] 🚫 Preload skipped – App is already open and running: $appName');
      return false;
    }

    state = state.copyWith(isPreloading: true);
    debugPrint('[ActionEngine] ⚡ Initiating Win32 CREATE_SUSPENDED for: $appName (Pinned: $isPinned)');

    try {
      final target = AppLauncherService.resolveLaunchCommand(appName);
      final success = await _channel.invokeMethod<bool>(
        'preloadSuspendedProcess',
        target,
      );

      final double estimatedSeconds = _estimateTimeSavedForApp(appName);
      final history = [...state.preloadedAppsHistory, appName];
      
      final item = PreloadedAppItem(
        appName: appName,
        isPinned: isPinned,
        confidence: confidence,
        preloadedAt: DateTime.now(),
        status: PreloadStatus.waiting,
        recordId: recordId,
        estimatedTimeSaved: estimatedSeconds,
      );

      final updatedPreloads = Map<String, PreloadedAppItem>.from(state.activePreloads);
      updatedPreloads[appName] = item;

      state = state.copyWith(
        isPreloading: false,
        lastPreloadedApp: appName,
        lastPreloadTime: DateTime.now(),
        preloadedAppsHistory: history.length > 20 ? history.sublist(history.length - 20) : history,
        activePreloads: updatedPreloads,
      );

      // Note: Telemetry for time saved is recorded ONLY when the user actually launches the app!

      // Toast only for confident predictions (Settings → Minimum Confidence)
      // or pinned apps; every slot is still preloaded silently.
      final notifyAbove = ref.read(appPrefsProvider).value?.minConfidence ?? 0.85;
      if (success == true && (isPinned || confidence >= notifyAbove)) {
        await _notify(
          'ZARI Intelligence • Instant Launch',
          '$appName is pre-warmed and ready to open (${(confidence * 100).round()}% likely next).',
        );
      }

      // Start automatic 7-minute correctness evaluation
      _start7MinuteEvaluation(appName, recordId);

      debugPrint('[ActionEngine] ✅ Preload executed for: $appName (Success: $success, Est. Acceleration: ${estimatedSeconds}s)');
      return success ?? false;
    } catch (e) {
      debugPrint('[ActionEngine] Preload error: $e');
      state = state.copyWith(isPreloading: false);
      return false;
    }
  }

  /// Automatically monitors whether user launches the preloaded app within 7 minutes
  void _start7MinuteEvaluation(String appName, String? recordId) {
    _evalTimers[appName]?.cancel();

    final baselinePids = _getMatchingPids(appName);
    final deadline = DateTime.now().add(_evalWindow);

    _evalTimers[appName] = Timer.periodic(_pollEvery, (timer) async {
      try {
        // Launched = a NEW process of the app that has a visible window. Counting any
        // new PID (the old rule) made Edge/Chrome/VS Code look "launched" every few
        // seconds, because they start background helper processes all the time.
        final hasLaunched = _getWindowedPids(appName).any((pid) => !baselinePids.contains(pid));

        if (hasLaunched) {
          timer.cancel();
          _evalTimers.remove(appName);

          // Mark Green (Launched / Confirmed)
          double estSeconds = _estimateTimeSavedForApp(appName);
          final updated = Map<String, PreloadedAppItem>.from(state.activePreloads);
          if (updated.containsKey(appName)) {
            estSeconds = updated[appName]!.estimatedTimeSaved;
            updated[appName] = updated[appName]!.copyWith(status: PreloadStatus.launched);
            state = state.copyWith(activePreloads: updated);
          }

          if (recordId != null && recordId.isNotEmpty) {
            await DatabaseHelper.instance.markInferenceCorrect(recordId, true);
            ref.invalidate(inferenceHistoryProvider);
          }

          // Credit telemetry ONLY on verified user launch!
          await ref.read(appPrefsProvider.notifier).recordPreloadSaved(seconds: estSeconds);
          clearCooldown(appName);

          debugPrint('[ActionEngine] 🟢 App launch confirmed within 7m: $appName -> MARKED CORRECT (GREEN) & saved ${estSeconds}s');
        } else if (DateTime.now().isAfter(deadline)) {
          timer.cancel();
          _evalTimers.remove(appName);

          // Mark Red (Expired / Unopened)
          final updated = Map<String, PreloadedAppItem>.from(state.activePreloads);
          if (updated.containsKey(appName)) {
            updated[appName] = updated[appName]!.copyWith(status: PreloadStatus.expired);
            state = state.copyWith(activePreloads: updated);
          }

          if (recordId != null && recordId.isNotEmpty) {
            await DatabaseHelper.instance.markInferenceCorrect(recordId, false);
            ref.invalidate(inferenceHistoryProvider);
          }

          // Register 20-minute cooldown so unopened app is not predicted in the immediate next cycle
          _expiredCooldowns[AppNameMatcher.canonical(appName)] = DateTime.now();

          debugPrint('[ActionEngine] 🔴 7m evaluation window expired for: $appName -> MARKED WRONG (RED) & Cooldown active for 20m');
        }
      } catch (e) {
        debugPrint('[ActionEngine] 7m auto-eval error: $e');
      }
    });
  }

  Set<int> _getMatchingPids(String appName) {
    final pids = <int>{};
    for (final p in ref.read(systemMonitorProvider).processes) {
      if (AppNameMatcher.sameApp(p.name, appName) ||
          AppNameMatcher.sameApp(p.displayName, appName) ||
          (p.windowTitle != null && AppNameMatcher.sameApp(p.windowTitle!, appName))) {
        pids.add(p.pid);
      }
    }
    return pids;
  }

  Set<int> _getWindowedPids(String appName) {
    final pids = <int>{};
    for (final p in ref.read(systemMonitorProvider).processes) {
      final title = p.windowTitle;
      if (title == null || title.trim().isEmpty) continue;
      if (AppNameMatcher.sameApp(p.name, appName) || AppNameMatcher.sameApp(p.displayName, appName)) {
        pids.add(p.pid);
      }
    }
    return pids;
  }

  bool _isAppRunning(String appName) => _getMatchingPids(appName).isNotEmpty;

  Future<void> _notify(String title, String message) async {
    final prefs = ref.read(appPrefsProvider).value;
    if (prefs != null && !prefs.predictionNotifications) {
      debugPrint('[ActionEngine] 🔕 Notifications disabled in Settings.');
      return;
    }
    try {
      final ok = await _channel.invokeMethod('showNativeToast', {
        'title': title,
        'message': message,
      });
      debugPrint('[ActionEngine] 🔔 Toast shown for 17s (native result: $ok)');
    } catch (e) {
      debugPrint('[ActionEngine] 🔔 Toast FAILED: $e');
    }
  }

  /// Instantly resumes or launches a preloaded application
  Future<bool> resumePreloadedApp(String appName) async {
    try {
      debugPrint('[ActionEngine] 🚀 Resuming preloaded application: $appName');

      // If it was in active preloads and waiting, mark launched and credit telemetry
      final updated = Map<String, PreloadedAppItem>.from(state.activePreloads);
      String? matchedKey;
      if (updated.containsKey(appName)) {
        matchedKey = appName;
      } else {
        for (final k in updated.keys) {
          if (AppNameMatcher.sameApp(k, appName)) {
            matchedKey = k;
            break;
          }
        }
      }

      if (matchedKey != null && updated[matchedKey]?.status == PreloadStatus.waiting) {
        final item = updated[matchedKey]!;
        updated[matchedKey] = item.copyWith(status: PreloadStatus.launched);
        state = state.copyWith(activePreloads: updated);
        _evalTimers[matchedKey]?.cancel();
        _evalTimers.remove(matchedKey);

        if (item.recordId != null && item.recordId!.isNotEmpty) {
          await DatabaseHelper.instance.markInferenceCorrect(item.recordId!, true);
          ref.invalidate(inferenceHistoryProvider);
        }
        await ref.read(appPrefsProvider.notifier).recordPreloadSaved(seconds: item.estimatedTimeSaved);
        clearCooldown(matchedKey);
      }

      final target = AppLauncherService.resolveLaunchCommand(appName);
      bool nativeLaunched = false;
      try {
        final res = await _channel.invokeMethod<bool>(
          'resumePreloadedApp',
          target,
        );
        nativeLaunched = res == true;
      } catch (e) {
        debugPrint('[ActionEngine] Native resumePreloadedApp channel call error: $e');
        nativeLaunched = false;
      }

      if (!nativeLaunched) {
        return await AppLauncherService.launchApp(appName);
      }
      return true;
    } catch (e) {
      debugPrint('[ActionEngine] Resume error: $e');
      return await AppLauncherService.launchApp(appName);
    }
  }

  /// Dynamic cold-start vs pre-warmed launch latency estimator (benchmark based)
  double _estimateTimeSavedForApp(String appName) {
    final lower = appName.toLowerCase();
    if (lower.contains('code') || lower.contains('studio') || lower.contains('photoshop') ||
        lower.contains('steam') || lower.contains('unity') || lower.contains('blender') ||
        lower.contains('premiere') || lower.contains('intellij')) {
      return 4.5;
    } else if (lower.contains('word') || lower.contains('excel') || lower.contains('powerpoint') ||
               lower.contains('outlook') || lower.contains('teams') || lower.contains('zoom') ||
               lower.contains('store')) {
      return 2.8;
    } else if (lower.contains('chrome') || lower.contains('firefox') || lower.contains('edge') ||
               lower.contains('discord') || lower.contains('spotify') || lower.contains('slack') ||
               lower.contains('player') || lower.contains('media')) {
      return 2.4;
    } else if (lower.contains('notepad') || lower.contains('calc') || lower.contains('cmd') ||
               lower.contains('terminal') || lower.contains('explorer')) {
      return 1.1;
    }
    return 2.2;
  }
}
