// ============================================================
//  services/sqlite_service.dart
//  DatabaseHelper using sqflite (sqflite_common_ffi on Desktop).
//  v4: adds context_snapshots table for model-training data.
// ============================================================

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/behavioral_log.dart';
import '../models/context_snapshot.dart';
import '../models/prediction_schedule.dart';

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const _dbName    = 'zari_local.db';
  static const _dbVersion = 5; // 4: context_snapshots, 5: user_profile (user class)

  Database? _db;

  Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  // ── Initialise ──────────────────────────────────────────────
  /// Fixed per-user location of the database. sqflite_ffi's default
  /// (getDatabasesPath) is `<working dir>\.dart_tool\sqflite_common_ffi\databases`:
  /// `flutter clean` deletes it, and a release exe started from another folder
  /// gets a different, empty database.
  static Future<String> databaseFile() async {
    final appData = Platform.isWindows ? Platform.environment['APPDATA'] : null;
    if (appData == null) return join(await getDatabasesPath(), _dbName);
    final dir = Directory(join(appData, 'ZARI'));
    await dir.create(recursive: true);
    return join(dir.path, _dbName);
  }

  /// One-time copy of the old database (with its WAL/SHM files, which hold
  /// changes not yet written to the main file). The old file is left in place.
  /// Returns true when a copy was made.
  @visibleForTesting
  static Future<bool> migrateLegacyDb(String from, String to) async {
    if (from == to || await File(to).exists() || !await File(from).exists()) return false;
    try {
      // Main file last: its presence marks a finished copy.
      for (final suffix in ['-wal', '-shm', '']) {
        final src = File('$from$suffix');
        if (await src.exists()) await src.copy('$to$suffix');
      }
    } catch (_) {
      for (final suffix in ['', '-wal', '-shm']) {
        try { await File('$to$suffix').delete(); } catch (_) {}
      }
      rethrow;   // next start retries
    }
    debugPrint('[SQLite] Moved database: $from -> $to');
    return true;
  }

  Future<Database> _initDb() async {
    final path = await databaseFile();
    try {
      await migrateLegacyDb(join(await getDatabasesPath(), _dbName), path);
    } catch (e) {
      debugPrint('[SQLite] Could not copy the old database: $e');   // starts fresh, old file untouched
    }

    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        try {
          await db.execute('PRAGMA journal_mode = WAL');
          await db.execute('PRAGMA synchronous = NORMAL');
          await db.execute('PRAGMA busy_timeout = 5000');
        } catch (_) {}
      },
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // ── v1 tables ──
    await db.execute('''
      CREATE TABLE behavioral_logs (
        id              TEXT PRIMARY KEY,
        user_id         TEXT NOT NULL,
        event_type      TEXT NOT NULL,
        payload         TEXT NOT NULL DEFAULT '{}',
        occurred_at     INTEGER NOT NULL,
        synced_to_cloud INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE ram_snapshots (
        id              TEXT PRIMARY KEY,
        user_id         TEXT NOT NULL,
        total_gb        REAL NOT NULL,
        used_gb         REAL NOT NULL,
        available_gb    REAL NOT NULL,
        usage_percent   REAL NOT NULL,
        snapshot_at     INTEGER NOT NULL
      )
    ''');

    // ── v2 table ──
    await db.execute('''
      CREATE TABLE inference_history (
        id              TEXT PRIMARY KEY,
        user_id         TEXT NOT NULL,
        predicted_app   TEXT NOT NULL,
        confidence      REAL NOT NULL,
        was_correct     INTEGER,
        predicted_at    INTEGER NOT NULL
      )
    ''');

    // ── v3 tables ──
    await _createV3Tables(db);

    // ── v4 tables ──
    await _createV4Tables(db);
    await _createV5Tables(db);

    // Indexes
    await db.execute(
      'CREATE INDEX idx_logs_synced ON behavioral_logs (synced_to_cloud)',
    );
    await db.execute(
      'CREATE INDEX idx_logs_user ON behavioral_logs (user_id)',
    );
  }

  Future<void> _createV3Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key   TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS prediction_schedules (
        id             TEXT PRIMARY KEY,
        day_of_week    INTEGER NOT NULL,
        start_hour     INTEGER NOT NULL,
        start_minute   INTEGER NOT NULL,
        end_hour       INTEGER NOT NULL,
        end_minute     INTEGER NOT NULL,
        is_enabled     INTEGER NOT NULL DEFAULT 1
      )
    ''');
  }

  Future<void> _createV4Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS context_snapshots (
        id                     TEXT PRIMARY KEY,
        user_id                TEXT NOT NULL,
        login_session_id       TEXT NOT NULL,
        captured_at            INTEGER NOT NULL,
        hour_of_day            INTEGER NOT NULL,
        day_of_week            INTEGER NOT NULL,
        is_weekend             INTEGER NOT NULL,
        wifi_connected         INTEGER NOT NULL,
        wifi_ssid              TEXT,
        wifi_signal_dbm        INTEGER,
        is_office_network      INTEGER NOT NULL,
        bluetooth_enabled      INTEGER NOT NULL,
        bluetooth_device_count INTEGER NOT NULL,
        battery_percent        REAL    NOT NULL,
        is_charging            INTEGER NOT NULL,
        cpu_temperature        REAL,
        ram_usage_percent      REAL    NOT NULL,
        ram_used_gb            REAL    NOT NULL,
        ram_total_gb           REAL    NOT NULL,
        foreground_apps        TEXT    NOT NULL DEFAULT '[]',
        foreground_app_count   INTEGER NOT NULL,
        synced_to_cloud        INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_snapshots_session '
      'ON context_snapshots (login_session_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_snapshots_synced '
      'ON context_snapshots (synced_to_cloud)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_snapshots_user '
      'ON context_snapshots (user_id)',
    );
  }

  /// One row per signed-in user: their SRS user class (general | developer | gamer).
  Future<void> _createV5Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_profile (
        uid        TEXT PRIMARY KEY,
        role       TEXT NOT NULL DEFAULT 'general',
        updated_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldV, int newV) async {
    if (oldV < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS inference_history (
          id              TEXT PRIMARY KEY,
          user_id         TEXT NOT NULL,
          predicted_app   TEXT NOT NULL,
          confidence      REAL NOT NULL,
          was_correct     INTEGER,
          predicted_at    INTEGER NOT NULL
        )
      ''');
    }
    if (oldV < 3) {
      await _createV3Tables(db);
    }
    if (oldV < 4) {
      await _createV4Tables(db);
    }
    if (oldV < 5) {
      await _createV5Tables(db);
    }
  }

  // ── CRUD – behavioral logs ──────────────────────────────────
  Future<String> insertLog(BehavioralLog log) async {
    final db = await database;
    await db.insert(
      'behavioral_logs',
      log.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return log.id;
  }

  Future<List<BehavioralLog>> getAllLogs(String userId) async {
    final db = await database;
    final rows = await db.query(
      'behavioral_logs',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'occurred_at DESC',
    );
    return rows.map(BehavioralLog.fromMap).toList();
  }

  Future<List<BehavioralLog>> getUnsyncedLogs(String userId) async {
    final db = await database;
    final rows = await db.query(
      'behavioral_logs',
      where: 'user_id = ? AND synced_to_cloud = 0',
      whereArgs: [userId],
      orderBy: 'occurred_at ASC',
    );
    return rows.map(BehavioralLog.fromMap).toList();
  }

  Future<void> markLogsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    final db        = await database;
    final inClause  = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      'UPDATE behavioral_logs SET synced_to_cloud = 1 '
          'WHERE id IN ($inClause)',
      ids,
    );
  }

  // ── Merge logic: Firebase ↔ SQLite ────────────────────────
  Future<MergeResult> mergeCloudLogs({
    required String userId,
    required List<BehavioralLog> cloudLogs,
  }) async {
    final db = await database;
    int inserted = 0, skipped = 0;

    await db.transaction((txn) async {
      for (final log in cloudLogs) {
        final existing = await txn.query(
          'behavioral_logs',
          columns: ['id', 'synced_to_cloud'],
          where: 'id = ?',
          whereArgs: [log.id],
        );

        if (existing.isEmpty) {
          await txn.insert(
            'behavioral_logs',
            log.markSynced().toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          inserted++;
        } else {
          final localSynced = (existing.first['synced_to_cloud'] as int) == 1;
          if (!localSynced) {
            await txn.rawUpdate(
              'UPDATE behavioral_logs SET synced_to_cloud = 1 WHERE id = ?',
              [log.id],
            );
          }
          skipped++;
        }
      }
    });

    debugPrint(
      '[DatabaseHelper] Merge – inserted=$inserted, skipped=$skipped',
    );
    return MergeResult(inserted: inserted, skipped: skipped);
  }

  Future<MergeResult> mergeCloudSnapshots({
    required String userId,
    required List<ContextSnapshot> cloudSnapshots,
  }) async {
    final db = await database;
    int inserted = 0, skipped = 0;

    await db.transaction((txn) async {
      for (final s in cloudSnapshots) {
        final existing = await txn.query(
          'context_snapshots',
          columns: ['id', 'synced_to_cloud'],
          where: 'id = ?',
          whereArgs: [s.id],
        );

        if (existing.isEmpty) {
          await txn.insert(
            'context_snapshots',
            s.markSynced().toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          inserted++;
        } else {
          final localSynced = (existing.first['synced_to_cloud'] as int) == 1;
          if (!localSynced) {
            await txn.rawUpdate(
              'UPDATE context_snapshots SET synced_to_cloud = 1 WHERE id = ?',
              [s.id],
            );
          }
          skipped++;
        }
      }
    });

    debugPrint(
      '[DatabaseHelper] Snapshots Merge – inserted=$inserted, skipped=$skipped',
    );
    return MergeResult(inserted: inserted, skipped: skipped);
  }

  // ── RAM snapshots ──────────────────────────────────────────
  Future<void> insertRamSnapshot({
    required String userId,
    required double totalGb,
    required double usedGb,
    required double availableGb,
    required double usagePercent,
  }) async {
    final db = await database;
    await db.insert('ram_snapshots', {
      'id': const Uuid().v4(),
      'user_id': userId,
      'total_gb': totalGb,
      'used_gb': usedGb,
      'available_gb': availableGb,
      'usage_percent': usagePercent,
      'snapshot_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<List<Map<String, dynamic>>> getRamHistory(
      String userId, {
        int limit = 100,
      }) async {
    final db = await database;
    return db.query(
      'ram_snapshots',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'snapshot_at DESC',
      limit: limit,
    );
  }

  // ── Inference history ──────────────────────────────────────
  Future<String> insertInferenceRecord({
    required String userId,
    required String predictedApp,
    required double confidence,
    bool? wasCorrect,
  }) async {
    final db = await database;
    final id = const Uuid().v4();
    await db.insert('inference_history', {
      'id': id,
      'user_id': userId,
      'predicted_app': predictedApp,
      'confidence': confidence,
      'was_correct': wasCorrect == null ? null : (wasCorrect ? 1 : 0),
      'predicted_at': DateTime.now().millisecondsSinceEpoch,
    });
    return id;
  }

  Future<void> markInferenceCorrect(String id, bool correct) async {
    final db = await database;
    await db.update(
      'inference_history',
      {'was_correct': correct ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, dynamic>>> getInferenceHistory({
    String? userId,
    int limit = 30,
  }) async {
    final db = await database;
    return db.query(
      'inference_history',
      where: userId != null ? 'user_id = ?' : null,
      whereArgs: userId != null ? [userId] : null,
      orderBy: 'predicted_at DESC',
      limit: limit,
    );
  }

  // ── App settings (key-value) ────────────────────────────────
  Future<String?> getSetting(String key) async {
    final db   = await database;
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  /// Every app setting (for the encrypted profile backup).
  Future<Map<String, String>> getAllSettings() async {
    final db = await database;
    final rows = await db.query('app_settings');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }

  /// The user's class id, or null when they have not chosen one.
  Future<String?> getUserRole(String uid) async {
    final rows = await (await database).query('user_profile', columns: ['role'], where: 'uid = ?', whereArgs: [uid]);
    return rows.isEmpty ? null : rows.first['role'] as String?;
  }

  Future<void> setUserRole(String uid, String role) async {
    await (await database).insert(
      'user_profile',
      {'uid': uid, 'role': role, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ── Database stats + optimisation (spec FR8.1) ─────────────
  static const _timedTables = {
    'behavioral_logs': 'occurred_at',
    'ram_snapshots': 'snapshot_at',
    'inference_history': 'predicted_at',
    'context_snapshots': 'captured_at',
  };

  /// Row count per table and the database file size in bytes.
  Future<({Map<String, int> rows, int sizeBytes, String path})> getStats() async {
    final db = await database;
    final rows = <String, int>{};
    for (final t in [..._timedTables.keys, 'app_settings', 'prediction_schedules']) {
      rows[t] = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $t')) ?? 0;
    }
    var size = 0;
    try {
      size = await File(db.path).length();
      final wal = File('${db.path}-wal');
      if (await wal.exists()) size += await wal.length();
    } catch (_) {}
    return (rows: rows, sizeBytes: size, path: db.path);
  }

  /// Deletes rows older than [keepDays] from the log tables, always keeping the
  /// newest [keepAtLeast] rows of each (business rule: never delete the recent
  /// rolling behavioural data), then VACUUMs. Returns the number of rows removed.
  Future<int> optimize({int keepDays = 30, int keepAtLeast = 500}) async {
    final db = await database;
    final cutoff = DateTime.now().subtract(Duration(days: keepDays)).millisecondsSinceEpoch;
    var removed = 0;
    for (final e in _timedTables.entries) {
      removed += await db.rawDelete(
        'DELETE FROM ${e.key} WHERE ${e.value} < ? AND rowid NOT IN '
        '(SELECT rowid FROM ${e.key} ORDER BY ${e.value} DESC LIMIT ?)',
        [cutoff, keepAtLeast],
      );
    }
    try {
      await db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      await db.execute('VACUUM');
    } catch (e) {
      debugPrint('[SQLite] VACUUM skipped: $e');
    }
    return removed;
  }

  // ── Prediction schedules ───────────────────────────────────
  Future<List<PredictionSchedule>> getAllSchedules() async {
    final db   = await database;
    final rows = await db.query(
      'prediction_schedules',
      orderBy: 'day_of_week ASC, start_hour ASC, start_minute ASC',
    );
    return rows.map(PredictionSchedule.fromMap).toList();
  }

  Future<void> insertSchedule(PredictionSchedule schedule) async {
    final db = await database;
    await db.insert(
      'prediction_schedules',
      schedule.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateSchedule(PredictionSchedule schedule) async {
    final db = await database;
    await db.update(
      'prediction_schedules',
      schedule.toMap(),
      where: 'id = ?',
      whereArgs: [schedule.id],
    );
  }

  Future<void> deleteSchedule(String id) async {
    final db = await database;
    await db.delete(
      'prediction_schedules',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ── Context snapshots ──────────────────────────────────────
  Future<void> insertContextSnapshot(ContextSnapshot s) async {
    final db = await database;
    await db.insert(
      'context_snapshots',
      s.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<ContextSnapshot>> getUnsyncedSnapshots(String userId) async {
    final db   = await database;
    final rows = await db.query(
      'context_snapshots',
      where: '(user_id = ? OR user_id = "background" OR user_id = "local_user") AND synced_to_cloud = 0',
      whereArgs: [userId],
      orderBy: 'captured_at ASC',
    );
    return rows.map(ContextSnapshot.fromMap).toList();
  }

  Future<void> insertContextSnapshotsBatch(List<ContextSnapshot> snapshots) async {
    if (snapshots.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final s in snapshots) {
      batch.insert(
        'context_snapshots',
        s.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<List<ContextSnapshot>> getAllContextSnapshots([String? userId, int limit = 500]) async {
    final db   = await database;
    final rows = await db.query(
      'context_snapshots',
      where: (userId != null && userId.isNotEmpty) ? 'user_id = ?' : null,
      whereArgs: (userId != null && userId.isNotEmpty) ? [userId] : null,
      orderBy: 'captured_at DESC',
      limit: limit,
    );
    return rows.map(ContextSnapshot.fromMap).toList();
  }

  Future<List<ContextSnapshot>> getSnapshotsForSession(
      String sessionId) async {
    final db   = await database;
    final rows = await db.query(
      'context_snapshots',
      where: 'login_session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'captured_at ASC',
    );
    return rows.map(ContextSnapshot.fromMap).toList();
  }

  Future<void> markSnapshotsSynced(List<String> ids) async {
    if (ids.isEmpty) return;
    final db       = await database;
    final inClause = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      'UPDATE context_snapshots SET synced_to_cloud = 1 '
          'WHERE id IN ($inClause)',
      ids,
    );
  }

  Future<int> getSnapshotCount(String userId) async {
    final db  = await database;
    final res = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM context_snapshots WHERE user_id = ?',
      [userId],
    );
    int count = (res.first['cnt'] as int?) ?? 0;
    if (count == 0) {
      final fallback = await db.rawQuery(
        'SELECT COUNT(*) as cnt FROM context_snapshots WHERE user_id = ? OR user_id = \'local_user\' OR user_id = \'local\' OR user_id = \'background\'',
        [userId],
      );
      count = (fallback.first['cnt'] as int?) ?? 0;
    }
    return count;
  }

  Future<PredictionSummary> getPredictionSummary(String userId) async {
    final db = await database;
    List<Map<String, Object?>> historyRows = await db.query(
      'inference_history',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    if (historyRows.isEmpty) {
      historyRows = await db.query(
        'inference_history',
        where: 'user_id = ? OR user_id = \'local\' OR user_id = \'local_user\'',
        whereArgs: [userId],
      );
    }
    final totalInferences = historyRows.length;
    final successfulInferences = historyRows.where((r) => r['was_correct'] == 1).length;
    final evaluatedCount = historyRows.where((r) => r['was_correct'] != null && (r['was_correct'] as int) >= 0).length;

    // Real hit rate only. (It used to show an invented 94.5% when nothing had been
    // scored yet.) 0 with evaluatedCount 0 means "not measured yet".
    double accuracy = 0.0;
    if (evaluatedCount > 0) {
      accuracy = (successfulInferences / evaluatedCount) * 100.0;
    }

    final preloadStr = await getSetting('preloads_count');
    int preloadsCount = int.tryParse(preloadStr ?? '0') ?? 0;
    if (preloadsCount == 0 || preloadsCount > successfulInferences) {
      preloadsCount = successfulInferences;
      await setSetting('preloads_count', preloadsCount.toString());
      final estTime = preloadsCount * 1.8;
      await setSetting('time_saved_seconds', estTime.toString());
    }

    // Accurately tally Context Snapshots & Behavioral Telemetry logs
    final snapRes = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM context_snapshots WHERE user_id = ?',
      [userId],
    );
    int totalLogs = (snapRes.first['cnt'] as int?) ?? 0;
    if (totalLogs == 0) {
      final fallbackRes = await db.rawQuery(
        'SELECT COUNT(*) as cnt FROM context_snapshots WHERE user_id = ? OR user_id = \'local_user\' OR user_id = \'local\' OR user_id = \'background\'',
        [userId],
      );
      totalLogs = (fallbackRes.first['cnt'] as int?) ?? 0;
    }
    if (totalLogs == 0) {
      final allSnaps = await db.rawQuery('SELECT COUNT(*) as cnt FROM context_snapshots');
      totalLogs = (allSnaps.first['cnt'] as int?) ?? 0;
    }

    final bRes = await db.rawQuery(
      'SELECT COUNT(*) as cnt FROM behavioral_logs WHERE user_id = ? OR user_id = \'local_user\' OR user_id = \'local\'',
      [userId],
    );
    totalLogs += (bRes.first['cnt'] as int?) ?? 0;

    final schedules = await getAllSchedules();

    return PredictionSummary(
      totalInferences: totalInferences,
      successfulInferences: successfulInferences,
      accuracy: accuracy,
      preloadsCount: preloadsCount,
      totalLogs: totalLogs,
      totalSchedules: schedules.length,
    );
  }

  // ── Data Management & Privacy ──────────────────────────────
  Future<void> clearContextHistory(String userId) async {
    final db = await database;
    await db.delete('behavioral_logs', where: 'user_id = ?', whereArgs: [userId]);
    await db.delete('context_snapshots', where: 'user_id = ?', whereArgs: [userId]);
    await db.delete('ram_snapshots', where: 'user_id = ?', whereArgs: [userId]);
  }

  Future<void> clearAllUserData(String userId) async {
    final db = await database;
    await db.delete('behavioral_logs', where: 'user_id = ?', whereArgs: [userId]);
    await db.delete('context_snapshots', where: 'user_id = ?', whereArgs: [userId]);
    await db.delete('ram_snapshots', where: 'user_id = ?', whereArgs: [userId]);
    await db.delete('inference_history', where: 'user_id = ?', whereArgs: [userId]);
  }

  Future<Map<String, dynamic>> exportUserData(String userId) async {
    final logs = await getAllLogs(userId);
    final snapshots = await getAllContextSnapshots(userId, 1000);
    final inferences = await getInferenceHistory(userId: userId, limit: 1000);
    return {
      'exported_at': DateTime.now().toIso8601String(),
      'user_id': userId,
      'behavioral_logs_count': logs.length,
      'context_snapshots_count': snapshots.length,
      'inferences_count': inferences.length,
      'behavioral_logs': logs.map((l) => l.toMap()).toList(),
      'context_snapshots': snapshots.map((s) => s.toMap()).toList(),
      'inference_history': inferences,
    };
  }

  // ── Housekeeping ───────────────────────────────────────────
  Future<void> purgeSyncedLogs({int olderThanDays = 30}) async {
    final db     = await database;
    final cutoff = DateTime.now()
        .subtract(Duration(days: olderThanDays))
        .millisecondsSinceEpoch;
    await db.delete(
      'behavioral_logs',
      where: 'synced_to_cloud = 1 AND occurred_at < ?',
      whereArgs: [cutoff],
    );
  }

  Future<void> close() async {
    _db?.close();
    _db = null;
  }
}

// ── Value objects ─────────────────────────────────────────────
class MergeResult {
  final int inserted;
  final int skipped;
  const MergeResult({required this.inserted, required this.skipped});
}

class PredictionSummary {
  final int totalInferences;
  final int successfulInferences;
  final double accuracy;
  final int preloadsCount;
  final int totalLogs;
  final int totalSchedules;

  const PredictionSummary({
    this.totalInferences = 0,
    this.successfulInferences = 0,
    this.accuracy = 0.0,
    this.preloadsCount = 0,
    this.totalLogs = 0,
    this.totalSchedules = 0,
  });

  String get accuracyFormatted => '${accuracy.toStringAsFixed(1)}%';
}