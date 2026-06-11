// ============================================================
//  models/ram_metrics.dart
// ============================================================

import 'package:equatable/equatable.dart';

class RamMetrics extends Equatable {
  final double totalGb;
  final double usedGb;
  final double availableGb;
  final double usagePercent;
  final DateTime timestamp;
  final List<ProcessInfo> topProcesses;

  const RamMetrics({
    required this.totalGb,
    required this.usedGb,
    required this.availableGb,
    required this.usagePercent,
    required this.timestamp,
    this.topProcesses = const [],
  });

  double get freeGb => totalGb - usedGb;

  factory RamMetrics.fromMap(Map<String, dynamic> map) => RamMetrics(
    totalGb: (map['total_gb'] as num).toDouble(),
    usedGb: (map['used_gb'] as num).toDouble(),
    availableGb: (map['available_gb'] as num).toDouble(),
    usagePercent: (map['usage_percent'] as num).toDouble(),
    timestamp: map['timestamp'] != null
        ? DateTime.fromMillisecondsSinceEpoch(
            map['timestamp'] is int ? map['timestamp'] as int : (map['timestamp'] as num).toInt())
        : DateTime.now(),
    topProcesses: (map['top_processes'] as List? ?? [])
        .map((e) => ProcessInfo.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );

  Map<String, dynamic> toMap() => {
    'total_gb': totalGb,
    'used_gb': usedGb,
    'available_gb': availableGb,
    'usage_percent': usagePercent,
    'timestamp': timestamp.millisecondsSinceEpoch,
    'top_processes': topProcesses.map((p) => p.toMap()).toList(),
  };

  @override
  List<Object?> get props =>
      [totalGb, usedGb, availableGb, usagePercent, timestamp];
}

// ── Process info ─────────────────────────────────────────────
class ProcessInfo extends Equatable {
  final int pid;
  final String name;
  final double memoryMb;
  final double cpuPercent;
  final bool isZombie;
  final String status;

  const ProcessInfo({
    required this.pid,
    required this.name,
    required this.memoryMb,
    required this.cpuPercent,
    required this.isZombie,
    required this.status,
  });

  factory ProcessInfo.fromMap(Map<String, dynamic> m) => ProcessInfo(
    pid: m['pid'] as int,
    name: m['name'] as String,
    memoryMb: (m['memory_mb'] as num).toDouble(),
    cpuPercent: (m['cpu_percent'] as num).toDouble(),
    isZombie: m['is_zombie'] as bool? ?? false,
    status: m['status'] as String? ?? 'running',
  );

  Map<String, dynamic> toMap() => {
    'pid': pid,
    'name': name,
    'memory_mb': memoryMb,
    'cpu_percent': cpuPercent,
    'is_zombie': isZombie,
    'status': status,
  };

  @override
  List<Object?> get props => [pid, name, memoryMb, cpuPercent, isZombie];
}