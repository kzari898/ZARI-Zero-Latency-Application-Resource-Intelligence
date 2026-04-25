// ============================================================
//  services/firebase_service.dart
//  Firebase Auth + Firestore operations + cloud-sync trigger.
// ============================================================

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/behavioral_log.dart';
import '../models/user_profile.dart';
import 'sqlite_service.dart';

// ── Providers ─────────────────────────────────────────────────
final firebaseServiceProvider = Provider<FirebaseService>(
      (ref) => FirebaseService(),
);

// ── Service ───────────────────────────────────────────────────
class FirebaseService {
  final FirebaseAuth      _auth = FirebaseAuth.instance;
  final FirebaseFirestore _fs   = FirebaseFirestore.instance;

  // ── Auth ───────────────────────────────────────────────────
  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<UserCredential> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<UserCredential> registerWithEmail(
      String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email, password: password);

  Future<void> signOut() => _auth.signOut();

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email);

  // ── User profile ───────────────────────────────────────────
  Future<void> saveUserProfile(UserProfile profile) async {
    await _fs
        .collection('users')
        .doc(profile.uid)
        .set(profile.toMap(), SetOptions(merge: true));
  }

  Future<UserProfile?> fetchUserProfile(String uid) async {
    final doc = await _fs.collection('users').doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return UserProfile.fromMap({'uid': uid, ...doc.data()!});
  }

  // ── Behavioral log sync ────────────────────────────────────
  /// Pushes unsynced local logs to Firestore,
  /// then calls [DatabaseHelper.mergeCloudLogs] for any cloud records
  /// that are newer than the local copy.
  Future<SyncReport> syncBehavioralLogs(String userId) async {
    int pushed = 0, merged = 0;

    try {
      // 1. Push local → cloud
      final unsyncedLocal =
      await DatabaseHelper.instance.getUnsyncedLogs(userId);

      if (unsyncedLocal.isNotEmpty) {
        final batch = _fs.batch();
        for (final log in unsyncedLocal) {
          final docRef = _fs
              .collection('users')
              .doc(userId)
              .collection('behavioral_logs')
              .doc(log.id);
          batch.set(docRef, log.toMap(), SetOptions(merge: true));
        }
        await batch.commit();

        await DatabaseHelper.instance
            .markLogsSynced(unsyncedLocal.map((l) => l.id).toList());
        pushed = unsyncedLocal.length;
      }

      // 2. Pull cloud → local (last 500 entries)
      final snapshot = await _fs
          .collection('users')
          .doc(userId)
          .collection('behavioral_logs')
          .orderBy('occurred_at', descending: true)
          .limit(500)
          .get();

      final cloudLogs = snapshot.docs
          .map((d) => BehavioralLog.fromMap({'id': d.id, ...d.data()}))
          .toList();

      final mergeResult = await DatabaseHelper.instance.mergeCloudLogs(
        userId: userId,
        cloudLogs: cloudLogs,
      );
      merged = mergeResult.inserted;

      debugPrint(
        '[FirebaseService] Sync done – pushed=$pushed, merged=$merged',
      );
    } on FirebaseException catch (e) {
      debugPrint('[FirebaseService] Sync error: ${e.message}');
      rethrow;
    }

    return SyncReport(pushed: pushed, merged: merged);
  }

  // ── RAM snapshot cloud archival ────────────────────────────
  Future<void> archiveRamSnapshot(
      String userId, Map<String, dynamic> snapshot) async {
    await _fs
        .collection('users')
        .doc(userId)
        .collection('ram_history')
        .add({...snapshot, 'archived_at': FieldValue.serverTimestamp()});
  }
}

// ── Value objects ─────────────────────────────────────────────
class SyncReport {
  final int pushed;
  final int merged;
  const SyncReport({required this.pushed, required this.merged});
}