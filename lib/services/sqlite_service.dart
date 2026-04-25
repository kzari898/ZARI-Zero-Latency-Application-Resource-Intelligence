// ============================================================
//  services/sqlite_service.dart
//  DatabaseHelper using sqflite (sqflite_common_ffi on Desktop).
//  Stores raw behavioral logs. Implements cloud ↔ local merge.
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/behavioral_log.dart';

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const _dbName    = 'zari_local.db';
  static const _dbVersion = 2;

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

    // Indexes for fast unsynced query
    await db.execute(
      'CREATE INDEX idx_logs_synced ON behavioral_logs (synced_to_cloud)',
    );
    await db.execute(
      'CREATE INDEX idx_logs_user ON behavioral_logs (user_id)',
    );
  }

  Future<void> _onUpgrade(Database db, int oldV, int newV) async {
    if (oldV < 2) {
      // v2: add inference_history table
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
    final db     = await database;
    final inClause = List.filled(ids.length, '?').join(',');
    await db.rawUpdate(
      'UPDATE behavioral_logs SET synced_to_cloud = 1 '
          'WHERE id IN ($inClause)',
      ids,
    );
  }

  // ── Merge logic: Firebase ↔ SQLite ────────────────────────
  /// Called after fetching [cloudLogs] from Firestore.
  /// Strategy:
  ///   1. For every cloud log, upsert into local DB (cloud wins on conflict).
  ///   2. For every local log NOT in cloudIds, keep local (will sync later).
  ///   3. Return the merged count.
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
          // New cloud record – insert locally
          await txn.insert(
            'behavioral_logs',
            log.markSynced().toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          inserted++;
        } else {
          // Already exists locally – mark as synced but don't overwrite
          final localSynced =
              (existing.first['synced_to_cloud'] as int) == 1;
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
      '[DatabaseHelper] Merge complete – inserted=$inserted, skipped=$skipped',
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

  // ── Housekeeping ───────────────────────────────────────────
  Future<void> purgeSyncedLogs({int olderThanDays = 30}) async {
    final db      = await database;
    final cutoff  = DateTime.now()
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