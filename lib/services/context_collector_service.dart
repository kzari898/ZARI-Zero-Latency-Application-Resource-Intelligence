// ============================================================
//  services/context_collector_service.dart
//  Silent background data collector for model training.
//
//  ▸ Starts on user login, stops on logout.
//  ▸ Fires once immediately, then every N minutes (default: 5).
//  ▸ Collects: time, WiFi SSID, Bluetooth, battery, CPU temp,
//              RAM metrics, top foreground process names.
//  ▸ Persists each snapshot to SQLite (context_snapshots table).
//  ▸ Appends each snapshot as a CSV row to:
//       <Documents>\ZARI_Data\context_snapshots.csv
//  ▸ Queues unsynced rows for Firebase upload.
//  ▸ ZERO UI changes — completely invisible to user.
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/context_snapshot.dart';
import '../models/ram_metrics.dart';
import 'sqlite_service.dart';

// ── Known office network SSIDs ────────────────────────────────
// Add your office WiFi name(s) here. Case-insensitive match.
const List<String> _kOfficeSSIDs = [
  'office',
  'office_wifi',
  'university',
  'uni_wifi',
  'college',
];

// ── Method channel (same as SystemMonitor) ────────────────────
const MethodChannel _kChannel =
    MethodChannel('com.zari.app/system_monitor');

// ═════════════════════════════════════════════════════════════
//  ContextCollectorService
// ═════════════════════════════════════════════════════════════
class ContextCollectorService {
  // Singleton
  ContextCollectorService._();
  static final ContextCollectorService instance = ContextCollectorService._();

  // ── Internal state ─────────────────────────────────────────
  Timer? _timer;
  String? _userId;
  String _loginSessionId = const Uuid().v4(); // refreshed on each start()
  bool _running = false;

  final Battery _battery = Battery();

  /// How often to snapshot (3 minutes).
  static const Duration _defaultInterval = Duration(minutes: 3);

  // ── Public API ─────────────────────────────────────────────

  /// Call this when the user logs in (or on app startup).
  void start({String userId = 'local_user'}) {
    final effectiveUid = userId.isNotEmpty ? userId : 'local_user';
    if (_running && _userId == effectiveUid) return;
    if (_running) stop(); // restart if already running with different id
    _userId = effectiveUid;
    _loginSessionId = const Uuid().v4();
    _running = true;

    debugPrint('[Collector] Started for user=$_userId session=$_loginSessionId');

    // First snapshot immediately, then periodic
    _takeSnapshot();
    _timer = Timer.periodic(_defaultInterval, (_) => _takeSnapshot());
  }

  /// Call this when the user logs out or app is disposed.
  void stop() {
    _timer?.cancel();
    _timer = null;
    _running = false;
    _userId = null;
    debugPrint('[Collector] Stopped');
  }

  /// Trigger an instantaneous snapshot on system events (e.g. Boot, Screen Unlock, Audio Jack).
  Future<void> captureTrigger(String triggerType) async {
    debugPrint('[Collector] ⚡ Instantaneous trigger snapshot: $triggerType');
    await _takeSnapshot();
  }

  /// Forcibly captures a fresh live context snapshot right now (used by "CAPTURE NOW" button).
  Future<ContextSnapshot?> captureNow({String? userId}) async {
    final effectiveUid = (userId != null && userId.isNotEmpty)
        ? userId
        : (_userId ?? 'local_user');
    _userId = effectiveUid;
    debugPrint('[Collector] 📸 Manual Capture Now requested for user=$effectiveUid');
    return await _takeSnapshot();
  }

  /// Reads snapshots from SQLite, and falls back to reading the shared CSV if SQLite is empty
  /// or missing background-collected rows.
  Future<List<ContextSnapshot>> loadAllSnapshots({String? userId, int limit = 500}) async {
    // 1. Query SQLite first
    List<ContextSnapshot> list = await DatabaseHelper.instance.getAllContextSnapshots(userId, limit);

    // 2. Also check the CSV file to ensure all background rows are included
    try {
      final file = await csvFile;
      if (await file.exists()) {
        final lines = await file.readAsLines();
        if (lines.length > 1) {
          final List<ContextSnapshot> fromCsv = [];
          for (int i = lines.length - 1; i >= 1 && fromCsv.length < limit; i--) {
            final line = lines[i].trim();
            if (line.isEmpty) continue;
            final snap = ContextSnapshot.fromCsvRow(line);
            if (snap != null) {
              if (userId == null || userId.isEmpty || snap.userId == userId || snap.userId == 'background' || snap.userId == 'local_user') {
                fromCsv.add(snap);
              }
            }
          }

          if (fromCsv.length > list.length) {
            // Populate SQLite asynchronously for caching
            Future(() async {
              try {
                await DatabaseHelper.instance.insertContextSnapshotsBatch(fromCsv);
              } catch (_) {}
            });
            list = fromCsv;
          }
        }
      }
    } catch (e) {
      debugPrint('[Collector] Error loading CSV snapshots: $e');
    }

    return list;
  }

  // ── Core snapshot cycle ────────────────────────────────────
  Future<ContextSnapshot?> _takeSnapshot() async {
    final uid = _userId;
    if (uid == null || uid.isEmpty) return null;

    try {
      final now = DateTime.now();

      // 1. Network
      final wifi = await _getWifiInfo();

      // 2. Bluetooth
      final bt = await _getBluetoothInfo();

      // 3. Battery
      double battery = 100.0;
      bool charging = false;
      try {
        battery = (await _battery.batteryLevel).toDouble();
        final st = await _battery.batteryState;
        charging = st == BatteryState.charging ||
            st == BatteryState.full ||
            st == BatteryState.connectedNotCharging;
      } catch (_) {}

      // 4. CPU temperature (via existing method channel)
      double? temp;
      try {
        temp = await _kChannel.invokeMethod<double>('getCpuTemperature');
      } catch (_) {
        if (kDebugMode) temp = 36.5; // stub for debug builds
      }

      // 5. RAM + process list (via existing method channel)
      double ramPct = 0, ramUsed = 0, ramTotal = 0;
      List<String> processes = [];
      try {
        final raw =
            await _kChannel.invokeMethod<Map<Object?, Object?>>('getRamMetrics');
        if (raw != null) {
          final data = Map<String, dynamic>.from(raw);
          ramPct   = (data['usage_percent'] as num?)?.toDouble() ?? 0;
          ramUsed  = (data['used_gb']       as num?)?.toDouble() ?? 0;
          ramTotal = (data['total_gb']      as num?)?.toDouble() ?? 0;
          final procs = data['top_processes'];
          if (procs is List) {
            final Set<String> uniqueApps = {};
            for (final p in procs) {
              String name = '';
              String? title;
              if (p is Map) {
                name = p['name']?.toString() ?? '';
                title = p['window_title']?.toString();
              } else if (p is String) {
                name = p;
              }
              if (name.isEmpty) continue;

              // Filter out system internal / background components (e.g. Program Manager, Windows Input Experience)
              if (ProcessInfo.isSystemProcess(name, title)) continue;

              // Use clean friendly app name (e.g., studio64 -> Android Studio, msedge -> Edge)
              final friendly = ProcessInfo.getFriendlyName(name);
              final clean = friendly.replaceAll('|', '-').trim();
              if (clean.isNotEmpty) {
                uniqueApps.add(clean);
              }
            }
            processes = uniqueApps.toList();
          }
        }
      } catch (_) {
        if (kDebugMode) {
          // stub data so CSV fills even without the C# backend
          ramPct   = 55.0;
          ramUsed  = 8.0;
          ramTotal = 16.0;
          processes = ['Google Chrome', 'VS Code', 'ZARI'];
        }
      }

      final snapshot = ContextSnapshot(
        id: const Uuid().v4(),
        userId: uid,
        loginSessionId: _loginSessionId,
        capturedAt: now,
        hourOfDay: now.hour,
        dayOfWeek: now.weekday,
        isWeekend: now.weekday >= 6,
        wifiConnected: wifi.connected,
        wifiSsid: wifi.ssid,
        wifiSignalDbm: wifi.signalDbm,
        isOfficeNetwork: _isOffice(wifi.ssid),
        bluetoothEnabled: bt.enabled,
        bluetoothDeviceCount: bt.deviceCount,
        batteryPercent: battery,
        isCharging: charging,
        cpuTemperatureCelsius: temp,
        ramUsagePercent: ramPct,
        ramUsedGb: ramUsed,
        ramTotalGb: ramTotal,
        foregroundApps: processes,
        foregroundAppCount: processes.length,
      );

      // 6. Persist to SQLite
      await DatabaseHelper.instance.insertContextSnapshot(snapshot);

      // 7. Append to CSV file
      await _appendToCsv(snapshot);

      debugPrint(
        '[Collector] Snapshot saved — '
        'wifi=${wifi.ssid} bt=${bt.deviceCount} '
        'ram=${ramPct.toStringAsFixed(1)}% apps=${processes.length}',
      );
      return snapshot;
    } catch (e, st) {
      debugPrint('[Collector] Error taking snapshot: $e\n$st');
      return null;
    }
  }

  // ── WiFi info (Windows: PowerShell netsh) ──────────────────
  Future<_WifiInfo> _getWifiInfo() async {
    bool connected = false;
    String? ssid;
    int? signalDbm;

    try {
      // connectivity_plus — fast check
      final result = await Connectivity().checkConnectivity();
      connected = result.contains(ConnectivityResult.wifi);
    } catch (_) {}

    if (connected && Platform.isWindows) {
      try {
        final result = await Process.run(
          'netsh',
          ['wlan', 'show', 'interfaces'],
          runInShell: true,
        );
        final out = result.stdout as String;
        ssid = _parseNetsh(out, 'SSID');
        final sigStr = _parseNetsh(out, 'Signal');
        if (sigStr != null) {
          // netsh gives Signal as "X%" on Windows, not dBm.
          // Convert: dBm ≈ (percent / 2) - 100
          final pct = int.tryParse(sigStr.replaceAll('%', '').trim());
          if (pct != null) signalDbm = (pct ~/ 2) - 100;
        }
      } catch (_) {}
    }

    return _WifiInfo(connected: connected, ssid: ssid, signalDbm: signalDbm);
  }

  String? _parseNetsh(String output, String key) {
    final lines = output.split('\n');
    for (final line in lines) {
      // Match lines like "   SSID                   : MyNetwork"
      final idx = line.indexOf(':');
      if (idx == -1) continue;
      final k = line.substring(0, idx).trim();
      if (k.toLowerCase() == key.toLowerCase()) {
        return line.substring(idx + 1).trim();
      }
    }
    return null;
  }

  // ── Bluetooth info (Windows: PowerShell Get-PnpDevice) ─────
  Future<_BtInfo> _getBluetoothInfo() async {
    bool enabled = false;
    int count = 0;

    if (Platform.isWindows) {
      try {
        final result = await Process.run(
          'powershell',
          [
            '-NoProfile',
            '-Command',
            r"Get-PnpDevice -Class Bluetooth -Status OK | Select-Object -ExpandProperty Name",
          ],
          runInShell: true,
        );
        final out = (result.stdout as String).trim();
        if (out.isNotEmpty && result.exitCode == 0) {
          final lines =
              out.split('\n').where((l) => l.trim().isNotEmpty).toList();
          // First device is usually the adapter itself
          enabled = lines.isNotEmpty;
          // Count = total lines minus 1 (adapter) = peripherals
          count = lines.length > 1 ? lines.length - 1 : 0;
        }
      } catch (_) {}
    }

    return _BtInfo(enabled: enabled, deviceCount: count);
  }

  // ── Office network check ───────────────────────────────────
  bool _isOffice(String? ssid) {
    if (ssid == null || ssid.isEmpty) return false;
    final lower = ssid.toLowerCase();
    return _kOfficeSSIDs.any((known) => lower.contains(known));
  }

  // ── CSV export ────────────────────────────────────────────
  /// Returns the CSV file path so callers can show it to the user.
  static Future<File> get csvFile async {
    final dir = await _dataDirectory();
    return File('${dir.path}${Platform.pathSeparator}context_snapshots.csv');
  }

  static Future<Directory> _dataDirectory() async {
    Directory dir;
    if (Platform.isWindows) {
      // On Windows, Documents may be redirected to OneDrive.
      // [Environment]::GetFolderPath('MyDocuments') returns the REAL path.
      String docsPath;
      try {
        final result = await Process.run(
          'powershell',
          ['-NoProfile', '-Command',
           "[System.Environment]::GetFolderPath('MyDocuments')"],
          runInShell: true,
        );
        docsPath = (result.stdout as String).trim();
        if (docsPath.isEmpty) throw Exception('empty');
      } catch (_) {
        // Fallback: use Flutter's path_provider (may not resolve OneDrive)
        final fallback = await getApplicationDocumentsDirectory();
        docsPath = fallback.path;
      }
      dir = Directory('$docsPath${Platform.pathSeparator}ZARI_Data');
    } else if (Platform.isMacOS || Platform.isLinux) {
      final docs = await getApplicationDocumentsDirectory();
      dir = Directory('${docs.path}${Platform.pathSeparator}ZARI_Data');
    } else {
      dir = await getApplicationDocumentsDirectory();
    }
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _appendToCsv(ContextSnapshot snapshot) async {
    final file = await csvFile;
    final writeHeader = !await file.exists() ||
        (await file.length()) == 0;

    final sink = file.openWrite(mode: FileMode.append);
    try {
      if (writeHeader) {
        sink.writeln(ContextSnapshot.csvHeader);
      }
      sink.writeln(snapshot.toCsvRow());
    } finally {
      await sink.flush();
      await sink.close();
    }
  }

  /// Export ALL snapshots from SQLite to CSV (one-shot full dump).
  /// Returns the path of the written file.
  Future<String> exportAllToCsv(String userId) async {
    final rows = await DatabaseHelper.instance.getAllContextSnapshots(userId);
    final file = await csvFile;
    final sink = file.openWrite(mode: FileMode.write); // overwrite
    try {
      sink.writeln(ContextSnapshot.csvHeader);
      for (final row in rows) {
        sink.writeln(row.toCsvRow());
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    debugPrint('[Collector] Full CSV export → ${file.path} (${rows.length} rows)');
    return file.path;
  }
}

// ── Small DTOs used internally ────────────────────────────────
class _WifiInfo {
  final bool connected;
  final String? ssid;
  final int? signalDbm;
  const _WifiInfo({required this.connected, this.ssid, this.signalDbm});
}

class _BtInfo {
  final bool enabled;
  final int deviceCount;
  const _BtInfo({required this.enabled, required this.deviceCount});
}
