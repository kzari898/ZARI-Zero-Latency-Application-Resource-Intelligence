// ============================================================
//  services/system_monitor.dart
//  SystemMonitor – Riverpod 3.x Notifier.
//    • Real-time RAM metrics (via Method Channel → C# backend)
//    • Zombie process detection
//    • Safety guard (temp > 40°C OR battery < 20%)
//    • Green Mode integration (slows polling when ON)
//    • Schedule blocking (skips prediction when in blocked window)
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'engine_status_service.dart';

import '../models/ram_metrics.dart';
import 'green_mode_service.dart';
import 'safety_settings_service.dart';
import 'schedule_service.dart';

// ── Provider ──────────────────────────────────────────────────
final systemMonitorProvider =
    NotifierProvider<SystemMonitorNotifier, SystemMonitorState>(
  SystemMonitorNotifier.new,
);

// ── Safety state ──────────────────────────────────────────────
enum SafetyReason { temperature, battery, ram, none }

class SafetyState {
  final bool isBlocked;
  final SafetyReason reason;
  final double? currentTemp;
  final double? currentBattery;
  final bool? isPluggedIn;
  final double tempThreshold;
  final double batteryThreshold;
  final double? currentRam;      // % of physical memory in use
  final double ramThreshold;     // at or over it predictions stop

  const SafetyState({
    this.isBlocked = false,
    this.reason = SafetyReason.none,
    this.currentTemp,
    this.currentBattery,
    this.isPluggedIn,
    this.tempThreshold = SafetySettings.defaultTempC,
    this.batteryThreshold = 20.0,
    this.currentRam,
    this.ramThreshold = SafetySettings.defaultRamPct,
  });

  String get message {
    switch (reason) {
      case SafetyReason.temperature:
        return 'SAFETY PROTOCOL: Temperature ${currentTemp?.toStringAsFixed(1)}°C '
            'exceeds ${tempThreshold.toStringAsFixed(0)}°C threshold. Pre-loading Blocked.';
      case SafetyReason.battery:
        return 'SAFETY PROTOCOL: Battery at '
            '${currentBattery?.toStringAsFixed(0)}% (below ${batteryThreshold.toStringAsFixed(0)}%). Pre-loading Blocked.';
      case SafetyReason.ram:
        return 'SAFETY PROTOCOL: RAM at ${currentRam?.toStringAsFixed(0)}% '
            '(limit ${ramThreshold.toStringAsFixed(0)}%). Predictions paused.';
      case SafetyReason.none:
        return '';
    }
  }
}

/// Same rules and order as the engine (ResourceSafetyGuard): hot (>=), low battery (<), RAM (>=).
/// A missing reading never blocks. Low battery only blocks when not plugged in.
SafetyReason safetyReasonFor({double? temp, double? battery, double? ram, bool? pluggedIn,
    required double maxTemp, required double minBattery, required double maxRam}) {
  if ((temp ?? 0) >= maxTemp) return SafetyReason.temperature;
  if (pluggedIn != true && (battery ?? 100) < minBattery) return SafetyReason.battery;
  if (ram != null && ram > 0 && ram >= maxRam) return SafetyReason.ram;
  return SafetyReason.none;
}

// ── Immutable state snapshot ──────────────────────────────────
class SystemMonitorState {
  final RamMetrics? ramMetrics;
  final SafetyState safetyState;
  final List<ProcessInfo> processes;
  final bool isPolling;
  final bool isPredictionBlocked; // true when schedule blocks inference
  final String? lastError;

  const SystemMonitorState({
    this.ramMetrics,
    this.safetyState = const SafetyState(),
    this.processes = const [],
    this.isPolling = false,
    this.isPredictionBlocked = false,
    this.lastError,
  });

  List<ProcessInfo> get zombieProcesses =>
      processes.where((p) => p.isZombie).toList();

  SystemMonitorState copyWith({
    RamMetrics? ramMetrics,
    SafetyState? safetyState,
    List<ProcessInfo>? processes,
    bool? isPolling,
    bool? isPredictionBlocked,
    String? lastError,
    bool clearError = false,
  }) {
    return SystemMonitorState(
      ramMetrics: ramMetrics ?? this.ramMetrics,
      safetyState: safetyState ?? this.safetyState,
      processes: processes ?? this.processes,
      isPolling: isPolling ?? this.isPolling,
      isPredictionBlocked:
          isPredictionBlocked ?? this.isPredictionBlocked,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  SystemMonitorNotifier
// ══════════════════════════════════════════════════════════════
class SystemMonitorNotifier extends Notifier<SystemMonitorState> {
  static const MethodChannel _channel =
      MethodChannel('com.zari.app/system_monitor');

  final Battery _battery = Battery();
  Timer? _pollingTimer;
  StreamSubscription<BatteryState>? _batterySubscription;

  // Thresholds are now read dynamically from safetySettingsProvider

  @override
  SystemMonitorState build() {
    ref.onDispose(_stopPolling);
    _startPolling();
    return const SystemMonitorState(isPolling: true);
  }

  // ── Polling interval (respects Green Mode) ─────────────────
  Duration get _pollInterval {
    try {
      return ref.read(greenModeProvider.notifier).pollInterval;
    } catch (_) {
      return const Duration(seconds: 3);
    }
  }

  // ── Start / stop ──────────────────────────────────────────
  void _startPolling() {
    // Defer the first poll by one microtask so build() returns the
    // initial state before _poll() tries to read `state`.
    Timer(Duration.zero, _poll);
    _pollingTimer =
        Timer.periodic(_pollInterval, (_) => _restartTimerAndPoll());
    _batterySubscription =
        _battery.onBatteryStateChanged.listen((_) => _poll());
  }

  /// Restarts the timer so that a Green Mode toggle takes effect
  /// immediately on the next tick.
  void _restartTimerAndPoll() {
    _pollingTimer?.cancel();
    _poll();
    _pollingTimer =
        Timer.periodic(_pollInterval, (_) => _restartTimerAndPoll());
  }

  void _stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _batterySubscription?.cancel();
    _batterySubscription = null;
  }

  // ── Poll cycle ────────────────────────────────────────────
  Future<void> _poll() async {
    // Check schedule blocking first
    bool blocked = false;
    try {
      blocked = ref.read(scheduleProvider.notifier).isBlockedNow();
    } catch (_) {}

    state = state.copyWith(isPredictionBlocked: blocked);

    try {
      if (!blocked) {
        await _fetchRamMetrics();   // first: the RAM rule in _checkSafety needs this reading
        await _checkSafety();
      } else {
        // Still check safety even when prediction is blocked
        await _checkSafety();
      }
      state = state.copyWith(clearError: true);
    } catch (e) {
      state = state.copyWith(lastError: e.toString());
      debugPrint('[SystemMonitor] Poll error: $e');
    }
  }

  // ── RAM & process data ────────────────────────────────────
  Future<void> _fetchRamMetrics() async {
    try {
      final result = await _channel.invokeMethod<Map<Object?, Object?>>(
        'getRamMetrics',
      );
      if (result == null) return;
      final data    = Map<String, dynamic>.from(result);
      final metrics = RamMetrics.fromMap(data);
      state = state.copyWith(
        ramMetrics: metrics,
        processes: metrics.topProcesses,
      );
    } catch (e, st) {
      // Catches both PlatformException and MissingPluginException
      // (MissingPluginException does not extend PlatformException)
      if (kDebugMode) {
        debugPrint('[SystemMonitor] Error fetching RAM metrics: $e\n$st');
        final mock = _mockRamMetrics();
        state = state.copyWith(ramMetrics: mock, processes: mock.topProcesses);
      }
    }
  }

  // ── Safety checks ─────────────────────────────────────────
  Future<void> _checkSafety() async {
    double? temp;
    double? battery;
    bool? isPluggedIn;

    try {
      battery = (await _battery.batteryLevel).toDouble();
      final bState = await _battery.batteryState;
      isPluggedIn = (bState == BatteryState.charging || bState == BatteryState.full || bState == BatteryState.connectedNotCharging);
    } catch (_) {}

    // Real CPU sensor reading from the background engine (WMI thermal zone),
    // when it is running. The native call below only ESTIMATES temperature from
    // CPU load (31 °C + load x 0.18), so it is a fallback, never the first choice.
    final engine = await EngineStatusService.read();
    if (engine != null && engine.isLive && engine.cpuTempC != null) {
      temp = engine.cpuTempC;
    } else {
      try {
        final raw = await _channel.invokeMethod<double>('getCpuTemperature');
        temp = raw;
      } catch (_) {
        // MissingPluginException or PlatformException – use debug stub
        if (kDebugMode) temp = 35.0;
      }
    }

    // Read dynamic thresholds (default 75 °C; the spec's 40 °C was raised to 75 °C)
    double maxTemp   = SafetySettings.defaultTempC;
    double minBatt   = 20.0;
    double maxRam    = SafetySettings.defaultRamPct;
    try {
      final settings = ref.read(safetySettingsProvider).value;
      if (settings != null) {
        maxTemp = settings.tempThresholdC;
        minBatt = settings.batteryThresholdPct;
        maxRam  = settings.ramThresholdPct;
      }
    } catch (_) {}
    final ram = state.ramMetrics?.usagePercent;

    final reason = safetyReasonFor(temp: temp, battery: battery, ram: ram, pluggedIn: isPluggedIn,
        maxTemp: maxTemp, minBattery: minBatt, maxRam: maxRam);
    state = state.copyWith(safetyState: SafetyState(
      isBlocked: reason != SafetyReason.none,
      reason: reason,
      currentTemp: temp,
      currentBattery: battery,
      isPluggedIn: isPluggedIn,
      tempThreshold: maxTemp,
      batteryThreshold: minBatt,
      currentRam: ram,
      ramThreshold: maxRam,
    ));
  }

  // ── Process termination (via C++ Win32 Method Channel) ───────
  Future<bool> terminateProcess(int pid) async {
    try {
      final success = await _channel.invokeMethod<bool>('terminateProcess', pid);
      if (success == true) {
        final updated = state.processes.where((p) => p.pid != pid).toList();
        state = state.copyWith(processes: updated);
        return true;
      }
    } catch (e) {
      debugPrint('[SystemMonitor] terminateProcess error: $e');
    }
    return false;
  }

  // ── Clear standby RAM via PowerShell ──────────────────────────
  Future<bool> clearStandbyRam() async {
    try {
      await Process.run(
        'powershell',
        ['-NoProfile', '-Command',
          '[System.GC]::Collect(); [System.GC]::WaitForPendingFinalizers(); [System.GC]::Collect()'],
        runInShell: true,
      );
      await Process.run(
        'powershell',
        ['-NoProfile', '-Command',
          r'Get-Process | ForEach-Object { try { $_.MinWorkingSet = $_.MinWorkingSet } catch {} }'],
        runInShell: true,
      );
      await _fetchRamMetrics();
      return true;
    } catch (e) {
      debugPrint('[SystemMonitor] clearStandbyRam error: $e');
      return false;
    }
  }

  // ── Mock data for debug builds ─────────────────────────────
  RamMetrics _mockRamMetrics() => RamMetrics(
        totalGb: 32.0,
        usedGb: 18.4,
        availableGb: 13.6,
        usagePercent: 57.5,
        timestamp: DateTime.now(),
        topProcesses: [
          const ProcessInfo(pid: 1024, name: 'chrome.exe',     windowTitle: 'New Tab - Google Chrome',   memoryMb: 2048, cpuPercent: 12.3, isZombie: false, status: 'running'),
          const ProcessInfo(pid: 2048, name: 'Discord.exe',    windowTitle: 'Discord',                   memoryMb: 512,  cpuPercent: 3.1,  isZombie: false, status: 'running'),
          const ProcessInfo(pid: 3200, name: 'zombie_svc.exe', windowTitle: '',                          memoryMb: 128,  cpuPercent: 0.0,  isZombie: true,  status: 'zombie'),
          const ProcessInfo(pid: 4096, name: 'Code.exe',       windowTitle: 'main.dart - ZARI - VS Code', memoryMb: 1024, cpuPercent: 8.7, isZombie: false, status: 'running'),
          const ProcessInfo(pid: 5512, name: 'Spotify.exe',    windowTitle: 'Spotify - Z.A.R.I.',        memoryMb: 768,  cpuPercent: 1.2,  isZombie: false, status: 'running'),
          const ProcessInfo(pid: 6100, name: 'WhatsApp.exe',   windowTitle: 'WhatsApp',                  memoryMb: 320,  cpuPercent: 0.5,  isZombie: false, status: 'running'),
          const ProcessInfo(pid: 7200, name: 'Notepad.exe',    windowTitle: 'Untitled - Notepad',        memoryMb: 42,   cpuPercent: 0.1,  isZombie: false, status: 'running'),
        ],
      );
}