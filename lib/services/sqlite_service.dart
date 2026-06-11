// ============================================================
//  services/sqlite_service.dart
//  DatabaseHelper using sqflite (sqflite_common_ffi on Desktop).
//  v3: adds app_settings + prediction_schedules tables.
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/behavioral_log.dart';
import '../models/prediction_schedule.dart';

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const _dbName    = 'zari_local.db';
  static const _dbVersion = 3; // bumped from 2

  Database? _db;

  Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  // ── Initialise ──────────────────────────────────────────────
  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path   = join(dbPath, _dbName);

    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) => db.execute('PRAGMA foreign_keys = ON'),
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
  Future<void> insertInferenceRecord({
    required String userId,
    required String predictedApp,
    required double confidence,
    bool? wasCorrect,
  }) async {
    final db = await database;
    await db.insert('inference_history', {
      'id': const Uuid().v4(),
      'user_id': userId,
      'predicted_app': predictedApp,
      'confidence': confidence,
      'was_correct': wasCorrect == null ? null : (wasCorrect ? 1 : 0),
      'predicted_at': DateTime.now().millisecondsSinceEpoch,
    });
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

  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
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

// ── Value object ──────────────────────────────────────────────
class MergeResult {
  final int inserted;
  final int skipped;
  const MergeResult({required this.inserted, required this.skipped});
}