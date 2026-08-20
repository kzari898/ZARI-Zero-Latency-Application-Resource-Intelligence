// ============================================================
//  models/context_snapshot.dart
//  One full context snapshot captured every N minutes.
//  Fields align 1-to-1 with the SQLite context_snapshots table
//  and the CSV export header in ContextCollectorService.
// ============================================================

import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'ram_metrics.dart';

class ContextSnapshot extends Equatable {
  // ── Identity ────────────────────────────────────────────────
  final String id;
  final String userId;
  final String loginSessionId; // groups all snapshots from one login session

  // ── Timestamp ───────────────────────────────────────────────
  final DateTime capturedAt;
  final int hourOfDay;    // 0-23
  final int dayOfWeek;    // 1=Mon … 7=Sun (Dart convention)
  final bool isWeekend;   // Sat or Sun

  // ── Network ─────────────────────────────────────────────────
  final bool wifiConnected;
  final String? wifiSsid;         // null if not on WiFi or cannot detect
  final int? wifiSignalDbm;       // negative integer, e.g. -65
  final bool isOfficeNetwork;     // derived: SSID matches known office list

  // ── Bluetooth ───────────────────────────────────────────────
  final bool bluetoothEnabled;
  final int bluetoothDeviceCount; // number of connected BT devices

  // ── Power ────────────────────────────────────────────────────
  final double batteryPercent;
  final bool isCharging;

  // ── Thermal ─────────────────────────────────────────────────
  final double? cpuTemperatureCelsius;

  // ── Memory ──────────────────────────────────────────────────
  final double ramUsagePercent;
  final double ramUsedGb;
  final double ramTotalGb;

  // ── Foreground apps ─────────────────────────────────────────
  final List<String> foregroundApps; // top process names
  final int foregroundAppCount;

  // ── Sync state ──────────────────────────────────────────────
  final bool syncedToCloud;

  const ContextSnapshot({
    required this.id,
    required this.userId,
    required this.loginSessionId,
    required this.capturedAt,
    required this.hourOfDay,
    required this.dayOfWeek,
    required this.isWeekend,
    required this.wifiConnected,
    this.wifiSsid,
    this.wifiSignalDbm,
    required this.isOfficeNetwork,
    required this.bluetoothEnabled,
    required this.bluetoothDeviceCount,
    required this.batteryPercent,
    required this.isCharging,
    this.cpuTemperatureCelsius,
    required this.ramUsagePercent,
    required this.ramUsedGb,
    required this.ramTotalGb,
    required this.foregroundApps,
    required this.foregroundAppCount,
    this.syncedToCloud = false,
  });

  // ── SQLite serialisation ────────────────────────────────────
  Map<String, dynamic> toMap() => {
        'id': id,
        'user_id': userId,
        'login_session_id': loginSessionId,
        'captured_at': capturedAt.millisecondsSinceEpoch,
        'hour_of_day': hourOfDay,
        'day_of_week': dayOfWeek,
        'is_weekend': isWeekend ? 1 : 0,
        'wifi_connected': wifiConnected ? 1 : 0,
        'wifi_ssid': wifiSsid,
        'wifi_signal_dbm': wifiSignalDbm,
        'is_office_network': isOfficeNetwork ? 1 : 0,
        'bluetooth_enabled': bluetoothEnabled ? 1 : 0,
        'bluetooth_device_count': bluetoothDeviceCount,
        'battery_percent': batteryPercent,
        'is_charging': isCharging ? 1 : 0,
        'cpu_temperature': cpuTemperatureCelsius,
        'ram_usage_percent': ramUsagePercent,
        'ram_used_gb': ramUsedGb,
        'ram_total_gb': ramTotalGb,
        'foreground_apps': jsonEncode(foregroundApps),
        'foreground_app_count': foregroundAppCount,
        'synced_to_cloud': syncedToCloud ? 1 : 0,
      };

  factory ContextSnapshot.fromMap(Map<String, dynamic> m) {
    List<String> apps = [];
    try {
      final raw = m['foreground_apps'];
      if (raw is String && raw.isNotEmpty) {
        apps = List<String>.from(jsonDecode(raw) as List);
      }
    } catch (_) {}

    return ContextSnapshot(
      id: m['id'] as String,
      userId: m['user_id'] as String,
      loginSessionId: m['login_session_id'] as String,
      capturedAt:
          DateTime.fromMillisecondsSinceEpoch(m['captured_at'] as int),
      hourOfDay: m['hour_of_day'] as int,
      dayOfWeek: m['day_of_week'] as int,
      isWeekend: (m['is_weekend'] as int) == 1,
      wifiConnected: (m['wifi_connected'] as int) == 1,
      wifiSsid: m['wifi_ssid'] as String?,
      wifiSignalDbm: m['wifi_signal_dbm'] as int?,
      isOfficeNetwork: (m['is_office_network'] as int) == 1,
      bluetoothEnabled: (m['bluetooth_enabled'] as int) == 1,
      bluetoothDeviceCount: m['bluetooth_device_count'] as int,
      batteryPercent: (m['battery_percent'] as num).toDouble(),
      isCharging: (m['is_charging'] as int) == 1,
      cpuTemperatureCelsius: (m['cpu_temperature'] as num?)?.toDouble(),
      ramUsagePercent: (m['ram_usage_percent'] as num).toDouble(),
      ramUsedGb: (m['ram_used_gb'] as num).toDouble(),
      ramTotalGb: (m['ram_total_gb'] as num).toDouble(),
      foregroundApps: apps,
      foregroundAppCount: m['foreground_app_count'] as int,
      syncedToCloud: (m['synced_to_cloud'] as int? ?? 0) == 1,
    );
  }

  // ── CSV row ─────────────────────────────────────────────────
  /// Returns a comma-separated row that matches [csvHeader].
  String toCsvRow() {
    String esc(String? v) {
      if (v == null) return '';
      // Wrap in quotes if contains comma, quote, or newline
      if (v.contains(',') || v.contains('"') || v.contains('\n')) {
        return '"${v.replaceAll('"', '""')}"';
      }
      return v;
    }

    return [
      esc(id),
      esc(userId),
      esc(loginSessionId),
      capturedAt.toIso8601String(),
      hourOfDay,
      dayOfWeek,
      isWeekend ? 1 : 0,
      wifiConnected ? 1 : 0,
      esc(wifiSsid),
      wifiSignalDbm ?? '',
      isOfficeNetwork ? 1 : 0,
      bluetoothEnabled ? 1 : 0,
      bluetoothDeviceCount,
      batteryPercent.toStringAsFixed(1),
      isCharging ? 1 : 0,
      cpuTemperatureCelsius?.toStringAsFixed(1) ?? '',
      ramUsagePercent.toStringAsFixed(2),
      ramUsedGb.toStringAsFixed(2),
      esc(foregroundApps.map((a) => a.replaceAll('|', '-')).join('|')), // pipe-separated inside a CSV cell
      foregroundAppCount,
    ].join(',');
  }

  /// CSV column header — must match [toCsvRow] order exactly.
  static const String csvHeader =
      'id,user_id,login_session_id,captured_at,hour_of_day,day_of_week,'
      'is_weekend,wifi_connected,wifi_ssid,wifi_signal_dbm,is_office_network,'
      'bluetooth_enabled,bluetooth_device_count,battery_percent,is_charging,'
      'cpu_temperature_c,ram_usage_percent,ram_used_gb,ram_total_gb,'
      'foreground_apps,foreground_app_count';

  ContextSnapshot markSynced() => ContextSnapshot(
        id: id,
        userId: userId,
        loginSessionId: loginSessionId,
        capturedAt: capturedAt,
        hourOfDay: hourOfDay,
        dayOfWeek: dayOfWeek,
        isWeekend: isWeekend,
        wifiConnected: wifiConnected,
        wifiSsid: wifiSsid,
        wifiSignalDbm: wifiSignalDbm,
        isOfficeNetwork: isOfficeNetwork,
        bluetoothEnabled: bluetoothEnabled,
        bluetoothDeviceCount: bluetoothDeviceCount,
        batteryPercent: batteryPercent,
        isCharging: isCharging,
        cpuTemperatureCelsius: cpuTemperatureCelsius,
        ramUsagePercent: ramUsagePercent,
        ramUsedGb: ramUsedGb,
        ramTotalGb: ramTotalGb,
        foregroundApps: foregroundApps,
        foregroundAppCount: foregroundAppCount,
        syncedToCloud: true,
      );

  /// Parses a CSV row into a [ContextSnapshot].
  static List<String> _parseCsvLine(String line) {
    final List<String> result = [];
    final StringBuffer current = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          current.write('"');
          i++; // skip escaped quote
        } else {
          inQuotes = !inQuotes;
        }
      } else if (char == ',' && !inQuotes) {
        result.add(current.toString());
        current.clear();
      } else {
        current.write(char);
      }
    }
    result.add(current.toString());
    return result;
  }

  static ContextSnapshot? fromCsvRow(String line) {
    if (line.trim().isEmpty || line.startsWith('id,')) return null;
    try {
      final cols = _parseCsvLine(line.trim());
      if (cols.length < 20) return null;

      final id = cols[0];
      final userId = cols[1];
      final sessionId = cols[2];
      final capturedAt = DateTime.tryParse(cols[3]) ?? DateTime.now();
      final hour = int.tryParse(cols[4]) ?? capturedAt.hour;
      final dow = int.tryParse(cols[5]) ?? capturedAt.weekday;
      final isWeekend = (int.tryParse(cols[6]) ?? 0) == 1;
      final wifiConn = (int.tryParse(cols[7]) ?? 0) == 1;
      final ssid = cols[8].isEmpty ? null : cols[8];
      final signal = int.tryParse(cols[9]);
      final isOffice = (int.tryParse(cols[10]) ?? 0) == 1;
      final btEnabled = (int.tryParse(cols[11]) ?? 0) == 1;
      final btCount = int.tryParse(cols[12]) ?? 0;
      final battery = double.tryParse(cols[13]) ?? 100.0;
      final isCharging = (int.tryParse(cols[14]) ?? 0) == 1;
      final cpuTemp = double.tryParse(cols[15]);
      final ramUsage = double.tryParse(cols[16]) ?? 0.0;
      final ramUsed = double.tryParse(cols[17]) ?? 0.0;
      final ramTotal = double.tryParse(cols[18]) ?? 0.0;
      final appsStr = cols[19];
      final apps = appsStr.isEmpty
          ? <String>[]
          : appsStr
              .split('|')
              .map((a) => ProcessInfo.getFriendlyName(a.trim()))
              .where((a) => a.isNotEmpty)
              .toList();
      final appCount = cols.length > 20 ? (int.tryParse(cols[20]) ?? apps.length) : apps.length;

      return ContextSnapshot(
        id: id,
        userId: userId,
        loginSessionId: sessionId,
        capturedAt: capturedAt,
        hourOfDay: hour,
        dayOfWeek: dow,
        isWeekend: isWeekend,
        wifiConnected: wifiConn,
        wifiSsid: ssid,
        wifiSignalDbm: signal,
        isOfficeNetwork: isOffice,
        bluetoothEnabled: btEnabled,
        bluetoothDeviceCount: btCount,
        batteryPercent: battery,
        isCharging: isCharging,
        cpuTemperatureCelsius: cpuTemp,
        ramUsagePercent: ramUsage,
        ramUsedGb: ramUsed,
        ramTotalGb: ramTotal,
        foregroundApps: apps,
        foregroundAppCount: appCount,
        syncedToCloud: false,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  List<Object?> get props => [id, userId, capturedAt];
}
