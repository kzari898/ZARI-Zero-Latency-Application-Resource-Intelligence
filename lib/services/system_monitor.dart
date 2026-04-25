// ============================================================
//  services/system_monitor.dart
//  SystemMonitor – Notifier-based service (Riverpod 3.x).
//    • Real-time RAM metrics (via Method Channel → C# backend)
//    • Zombie process detection
//    • Safety guard (temp > 40°C OR battery < 20%)
// ============================================================

import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/ram_metrics.dart';

// ── Provider ──────────────────────────────────────────────────
final systemMonitorProvider =
    NotifierProvider<SystemMonitorNotifier, SystemMonitorState>(
  SystemMonitorNotifier.new,
);

// ── Safety state ──────────────────────────────────────────────
enum SafetyReason { temperature, battery, none }

class SafetyState {
  final bool isBlocked;
  final SafetyReason reason;
  final double? currentTemp;
  final double? currentBattery;

  const SafetyState({
    this.isBlocked = false,
    this.reason = SafetyReason.none,
    this.currentTemp,
    this.currentBattery,
  });

  String get message {
    switch (reason) {
      case SafetyReason.temperature:
        return 'SAFETY PROTOCOL: Temperature ${currentTemp?.toStringAsFixed(1)}°C '
            'exceeds 40°C threshold. Pre-loading Blocked.';
      case SafetyReason.battery:
        return 'SAFETY PROTOCOL: Battery at '
            '${currentBattery?.toStringAsFixed(0)}% (below 20%). Pre-loading Blocked.';
      case SafetyReason.none:
        return '';
    }
  }
}

// ── Immutable state snapshot ──────────────────────────────────
class SystemMonitorState {
  final RamMetrics? ramMetrics;
  final SafetyState safetyState;
  final List<ProcessInfo> processes;
  final bool isPolling;
  final String? lastError;

  const SystemMonitorState({
    this.ramMetrics,
    this.safetyState = const SafetyState(),
    this.processes = const [],
    this.isPolling = false,
    this.lastError,
  });

  /// Convenience getter – filters zombie processes from the process list.
  List<ProcessInfo> get zombieProcesses =>
      processes.where((p) => p.isZombie).toList();

  SystemMonitorState copyWith({
    RamMetrics? ramMetrics,
    SafetyState? safetyState,
    List<ProcessInfo>? processes,
    bool? isPolling,
    String? lastError,
    bool clearError = false,
  }) {
    return SystemMonitorState(
      ramMetrics: ramMetrics ?? this.ramMetrics,
      safetyState: safetyState ?? this.safetyState,
      processes: processes ?? this.processes,
      isPolling: isPolling ?? this.isPolling,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  SystemMonitorNotifier  (Riverpod 3.x Notifier)
// ══════════════════════════════════════════════════════════════
class SystemMonitorNotifier extends Notifier<SystemMonitorState> {
  // ── Method Channel (talks to C#/.NET backend) ─────────────
  static const MethodChannel _channel =
      MethodChannel('com.zari.app/system_monitor');

  // ── Internal ──────────────────────────────────────────────
  final Battery _battery = Battery();
  Timer? _pollingTimer;
  StreamSubscription<BatteryState>? _batterySubscription;

  static const Duration _pollInterval   = Duration(seconds: 3);
  static const double   _maxTempCelsius  = 40.0;
  static const double   _minBatteryPct   = 20.0;

  // ── Riverpod lifecycle ────────────────────────────────────
  @override
  SystemMonitorState build() {
    ref.onDispose(_stopPolling);
    _startPolling();
    return const SystemMonitorState(isPolling: true);
  }

  // ── Start / stop ──────────────────────────────────────────
  void _startPolling() {
    _poll();
    _pollingTimer = Timer.periodic(_pollInterval, (_) => _poll());
    _batterySubscription =
        _battery.onBatteryStateChanged.listen((_) => _poll());
  }

  void _stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _batterySubscription?.cancel();
    _batterySubscription = null;
  }

  // ── Poll cycle ────────────────────────────────────────────
  Future<void> _poll() async {
    try {
      await Future.wait([_fetchRamMetrics(), _checkSafety()]);
      state = state.copyWith(clearError: true);
    } catch (e) {
      state = state.copyWith(lastError: e.toString());
      debugPrint('[SystemMonitor] Poll error: $e');
    }
  }

  // ── RAM & process data (via Method Channel → C# backend) ──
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
    } on PlatformException catch (e) {
      debugPrint('[SystemMonitor] getRamMetrics PlatformException: $e');
      if (kDebugMode) {
        final mock = _mockRamMetrics();
        state = state.copyWith(ramMetrics: mock, processes: mock.topProcesses);
      }
    }
  }

  // ── Safety checks ─────────────────────────────────────────
  Future<void> _checkSafety() async {
    double? temp;
    double? battery;

    try {
      battery = (await _battery.batteryLevel).toDouble();
    } catch (_) {}

    try {
      final raw = await _channel.invokeMethod<double>('getCpuTemperature');
      temp = raw;
    } on PlatformException catch (_) {
      if (kDebugMode) temp = 35.0;
    }

    final overTemp   = (temp    ?? 0)   > _maxTempCelsius;
    final lowBattery = (battery ?? 100) < _minBatteryPct;

    final SafetyState safety;
    if (overTemp) {
      safety = SafetyState(
        isBlocked: true,
        reason: SafetyReason.temperature,
        currentTemp: temp,
        currentBattery: battery,
      );
    } else if (lowBattery) {
      safety = SafetyState(
        isBlocked: true,
        reason: SafetyReason.battery,
        currentTemp: temp,
        currentBattery: battery,
      );
    } else {
      safety = SafetyState(
        currentTemp: temp,
        currentBattery: battery,
      );
    }
    state = state.copyWith(safetyState: safety);
  }

  // ── Process termination (via Method Channel → C# backend) ─
  Future<bool> terminateProcess(int pid) async {
    try {
      final success = await _channel.invokeMethod<bool>(
        'terminateProcess',
        {'pid': pid},
      );
      if (success == true) {
        final updated = state.processes.where((p) => p.pid != pid).toList();
        state = state.copyWith(processes: updated);
        return true;
      }
    } on PlatformException catch (e) {
      debugPrint('[SystemMonitor] terminateProcess error: $e');
    }
    return false;
  }

  // ── Mock data for debug builds ─────────────────────────────
  RamMetrics _mockRamMetrics() => RamMetrics(
        totalGb: 32.0,
        usedGb: 18.4,
        availableGb: 13.6,
        usagePercent: 57.5,
        timestamp: DateTime.now(),
        topProcesses: [
          const ProcessInfo(pid: 1024, name: 'chrome.exe',     memoryMb: 2048, cpuPercent: 12.3, isZombie: false, status: 'running'),
          const ProcessInfo(pid: 2048, name: 'discord.exe',    memoryMb: 512,  cpuPercent: 3.1,  isZombie: false, status: 'running'),
          const ProcessInfo(pid: 3200, name: 'zombie_svc.exe', memoryMb: 128,  cpuPercent: 0.0,  isZombie: true,  status: 'zombie'),
          const ProcessInfo(pid: 4096, name: 'vscode.exe',     memoryMb: 1024, cpuPercent: 8.7,  isZombie: false, status: 'running'),
          const ProcessInfo(pid: 5512, name: 'steam.exe',      memoryMb: 768,  cpuPercent: 1.2,  isZombie: false, status: 'running'),
        ],
      );
}