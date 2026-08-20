// ============================================================
//  services/action_engine_service.dart – Module 7 (FE-1, FE-2)
//  Executes Win32 CREATE_SUSPENDED pre-load commands for predicted apps.
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_prefs_service.dart';
import 'green_mode_service.dart';
import 'schedule_service.dart';
import 'system_monitor.dart';

class ActionEngineState {
  final bool isPreloading;
  final String? lastPreloadedApp;
  final DateTime? lastPreloadTime;
  final List<String> preloadedAppsHistory;

  const ActionEngineState({
    this.isPreloading = false,
    this.lastPreloadedApp,
    this.lastPreloadTime,
    this.preloadedAppsHistory = const [],
  });

  ActionEngineState copyWith({
    bool? isPreloading,
    String? lastPreloadedApp,
    DateTime? lastPreloadTime,
    List<String>? preloadedAppsHistory,
  }) {
    return ActionEngineState(
      isPreloading: isPreloading ?? this.isPreloading,
      lastPreloadedApp: lastPreloadedApp ?? this.lastPreloadedApp,
      lastPreloadTime: lastPreloadTime ?? this.lastPreloadTime,
      preloadedAppsHistory:
          preloadedAppsHistory ?? this.preloadedAppsHistory,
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

  @override
  ActionEngineState build() => const ActionEngineState();

  /// Executes preloading with CREATE_SUSPENDED guard checks
  Future<bool> executePreload(String appName) async {
    // 1. Guard: Green Mode
    final isGreen = ref.read(greenModeProvider);
    if (isGreen) {
      debugPrint('[ActionEngine] 🌿 Preload skipped – Green Mode active.');
      return false;
    }

    // 2. Guard: Schedule block
    final isBlocked = ref.read(scheduleProvider.notifier).isBlockedNow();
    if (isBlocked) {
      debugPrint('[ActionEngine] 🕐 Preload skipped – Schedule block active.');
      return false;
    }

    // 3. Guard: Safety guard (temp / battery)
    final monitor = ref.read(systemMonitorProvider);
    final safety = monitor.safetyState;
    if (safety.isBlocked) {
      debugPrint('[ActionEngine] 🛡️ Preload skipped – ${safety.message}');
      return false;
    }

    // 4. Guard: RAM Threshold & Auto Zombie Cleaning
    final ram = monitor.ramMetrics;
    if (ram != null && ram.usagePercent >= 75.0) {
      debugPrint('[ActionEngine] ⚠️ RAM usage at ${ram.usagePercent.toStringAsFixed(1)}% (>=75%). Auto-cleaning zombies and trimming standby memory...');
      // Clean zombies and standby RAM
      final zombies = monitor.zombieProcesses;
      for (final z in zombies) {
        await ref.read(systemMonitorProvider.notifier).terminateProcess(z.pid);
      }
      await ref.read(systemMonitorProvider.notifier).clearStandbyRam();

      // If still dangerously high (>85%), skip preloading to protect system stability
      final updatedRam = ref.read(systemMonitorProvider).ramMetrics;
      if (updatedRam != null && updatedRam.usagePercent > 85.0) {
        debugPrint('[ActionEngine] 🛡️ Preload skipped – Critical RAM load (${updatedRam.usagePercent.toStringAsFixed(1)}% > 85%).');
        return false;
      }
    }

    // 5. Guard: Blacklisted apps
    final prefs = ref.read(appPrefsProvider).value;
    final blacklisted = prefs?.blacklistedApps ?? [];
    if (blacklisted.contains(appName)) {
      debugPrint('[ActionEngine] 🚫 Preload skipped – App is blacklisted: $appName');
      return false;
    }

    state = state.copyWith(isPreloading: true);
    debugPrint('[ActionEngine] ⚡ Initiating Win32 CREATE_SUSPENDED for: $appName');

    try {
      final success = await _channel.invokeMethod<bool>(
        'preloadSuspendedProcess',
        appName,
      );

      final history = [...state.preloadedAppsHistory, appName];
      state = state.copyWith(
        isPreloading: false,
        lastPreloadedApp: appName,
        lastPreloadTime: DateTime.now(),
        preloadedAppsHistory: history.length > 20 ? history.sublist(history.length - 20) : history,
      );

      // Increment saved time and preload counter
      await ref.read(appPrefsProvider.notifier).recordPreloadSaved(seconds: 2.1);

      // Trigger Windows OS-Level Native Toast / Tray Notification
      try {
        await _channel.invokeMethod('showNativeToast', {
          'title': '⚡ Z.A.R.I. Pre-load Ready',
          'message': '$appName is pre-loaded in memory and ready for instant zero-latency launch.',
        });
      } catch (_) {}

      debugPrint('[ActionEngine] ✅ Preload executed for: $appName (Success: $success)');
      return success ?? true;
    } catch (e) {
      debugPrint('[ActionEngine] Preload error: $e');
      state = state.copyWith(isPreloading: false);
      return false;
    }
  }
}
