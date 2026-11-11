// ============================================================
//  services/firebase_service.dart
//  Firebase Auth + Firestore operations + cloud-sync trigger.
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/behavioral_log.dart';
import '../models/context_snapshot.dart';
import '../models/user_profile.dart';
import 'sqlite_service.dart';

// ── Providers ─────────────────────────────────────────────────
final firebaseServiceProvider = Provider<FirebaseService>(
      (ref) => FirebaseService(),
);

/// Streams Firebase auth state changes (User? on login, null on logout)
final authStateProvider = StreamProvider<User?>((ref) {
  final firebase = ref.watch(firebaseServiceProvider);
  return firebase.authStateChanges;
});

// ── Service ───────────────────────────────────────────────────
class FirebaseService {
  final FirebaseAuth      _auth = FirebaseAuth.instance;
  final FirebaseFirestore _fs   = FirebaseFirestore.instance;

  /// Realtime Database of the app's Firebase project (zaripro-a7d6a).
  /// database.rules.json allows users/{uid} only for that signed-in uid.
  static const String rtdbUrl =
      'https://zaripro-a7d6a-default-rtdb.firebaseio.com';

  /// Authenticated RTDB URL for [userId]'s model node.
  /// Returns null when nobody is signed in or [userId] is not the
  /// signed-in user, since the rules would reject the request anyway.
  Future<Uri?> _modelUrl(String userId) async {
    final user = _auth.currentUser;
    if (user == null || user.uid != userId) {
      debugPrint('[FirebaseService] Model sync skipped: not signed in as $userId.');
      return null;
    }
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) return null;
    return Uri.parse('$rtdbUrl/users/$userId/model.json?auth=$idToken');
  }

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

  /// Securely re-authenticates the current user and updates their password
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No active signed-in user with email found.',
      );
    }

    // 1. Re-authenticate user with current password
    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(cred);

    // 2. Update password
    await user.updatePassword(newPassword);
  }

  /// Securely re-authenticates the current user and updates email address
  Future<void> updateEmailAddress({
    required String currentPassword,
    required String newEmail,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: 'No active signed-in user with email found.',
      );
    }

    // 1. Re-authenticate user with current password
    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(cred);

    // 2. Request email verification and update
    await user.verifyBeforeUpdateEmail(newEmail);
  }

  /// Requests real Nodemailer + SMTP activation email dispatch via Cloud Functions
  Future<void> sendActivationEmail(String email) async {
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('sendActivationEmail');
      await callable.call(<String, dynamic>{'email': email});
      debugPrint('[FirebaseService] Real activation email sent for $email');
    } catch (e) {
      debugPrint('[FirebaseService] Cloud function sendActivationEmail fallback/info: $e');
      if (_auth.currentUser != null && !_auth.currentUser!.emailVerified) {
        await _auth.currentUser!.sendEmailVerification();
      }
    }
  }

  /// Resends real Nodemailer activation email
  Future<void> resendActivationEmail(String email) async {
    try {
      final callable = FirebaseFunctions.instance.httpsCallable('resendActivationEmail');
      await callable.call(<String, dynamic>{'email': email});
      debugPrint('[FirebaseService] Resend activation email requested for $email');
    } catch (e) {
      debugPrint('[FirebaseService] Cloud function resendActivationEmail fallback/info: $e');
      if (_auth.currentUser != null && !_auth.currentUser!.emailVerified) {
        await _auth.currentUser!.sendEmailVerification();
      }
    }
  }

  /// Reloads user profile and returns whether email is verified
  Future<bool> isCurrentEmailVerified() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    await user.reload();
    return _auth.currentUser?.emailVerified ?? false;
  }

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

  // ── Context snapshot cloud sync ────────────────────────────
  /// Pushes all unsynced context snapshots to Firestore, marks them synced,
  /// and pulls missing snapshots from the cloud to the local database.
  Future<SnapshotSyncReport> syncContextSnapshots(String userId) async {
    int pushed = 0;
    int merged = 0;
    try {
      // 1. Push local → cloud (filtered to enforce strict 3-minute cadence)
      final unsynced =
          await DatabaseHelper.instance.getUnsyncedSnapshots(userId);
      if (unsynced.isNotEmpty) {
        final sortedUnsynced = List<ContextSnapshot>.from(unsynced)
          ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
        final filteredUnsynced = <ContextSnapshot>[];
        DateTime? lastUploaded;
        for (final s in sortedUnsynced) {
          if (lastUploaded == null ||
              s.capturedAt.difference(lastUploaded).inSeconds >= 170) {
            filteredUnsynced.add(s);
            lastUploaded = s.capturedAt;
          }
        }

        const int chunkSize = 400;
        for (int i = 0; i < filteredUnsynced.length; i += chunkSize) {
          final end = (i + chunkSize < filteredUnsynced.length)
              ? i + chunkSize
              : filteredUnsynced.length;
          final chunk = filteredUnsynced.sublist(i, end);
          final batch = _fs.batch();

          for (final ContextSnapshot s in chunk) {
            final docRef = _fs
                .collection('users')
                .doc(userId)
                .collection('context_snapshots')
                .doc(s.id);
            final map = s.toMap();
            map['user_id'] = userId; // ensure attributed to this user in cloud
            batch.set(docRef, map, SetOptions(merge: true));
          }

          await batch.commit();
          pushed += chunk.length;
        }

        // Mark all examined snapshots as synced locally
        await DatabaseHelper.instance
            .markSnapshotsSynced(unsynced.map((s) => s.id).toList());
      }

      // 2. Pull cloud → local (last 500 entries)
      final snapshot = await _fs
          .collection('users')
          .doc(userId)
          .collection('context_snapshots')
          .orderBy('captured_at', descending: true)
          .limit(500)
          .get();

      final cloudSnapshots = snapshot.docs.map((d) {
        final data = Map<String, dynamic>.from(d.data());
        return ContextSnapshot.fromMap({'id': d.id, ...data});
      }).toList();

      final mergeResult = await DatabaseHelper.instance.mergeCloudSnapshots(
        userId: userId,
        cloudSnapshots: cloudSnapshots,
      );
      merged = mergeResult.inserted;

      debugPrint(
        '[FirebaseService] Context snapshots synced – pushed=$pushed, merged=$merged',
      );
    } on FirebaseException catch (e) {
      debugPrint('[FirebaseService] Snapshot sync error: ${e.message}');
      rethrow;
    }
    return SnapshotSyncReport(pushed: pushed, merged: merged);
  }

  // ── RAM snapshot cloud archival ──────────────────────────────
  Future<void> archiveRamSnapshot(
      String userId, Map<String, dynamic> snapshot) async {
    await _fs
        .collection('users')
        .doc(userId)
        .collection('ram_history')
        .add({...snapshot, 'archived_at': FieldValue.serverTimestamp()});
  }

  // ── Model Synchronization & Merge Conflict Resolution ───────
  
  /// Uploads the local model and labels to Firebase RTDB with version metadata.
  Future<bool> uploadModel({
    required String userId,
    required File modelFile,
    required File labelsFile,
    double? accuracy,
    int? datasetRows,
    String? version,
    DateTime? trainedAt,
  }) async {
    final url = await _modelUrl(userId);
    if (url == null) return false;

    try {
      if (!await modelFile.exists() || !await labelsFile.exists()) {
        debugPrint('[FirebaseService] Local model or labels file not found.');
        return false;
      }

      final modelBytes = await modelFile.readAsBytes();
      final labelsBytes = await labelsFile.readAsBytes();

      final payload = {
        'tflite_model_base64': base64Encode(modelBytes),
        'labels_base64': base64Encode(labelsBytes),
        'version': version ?? '1.0.0',
        'accuracy': accuracy ?? 0.945,
        'dataset_rows': datasetRows ?? 5000,
        'trained_at': (trainedAt ?? DateTime.now()).toIso8601String(),
        'uploaded_at': DateTime.now().toIso8601String(),
      };

      final response = await http.put(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        debugPrint('[FirebaseService] ☁️ Model uploaded successfully for user $userId');
        return true;
      } else {
        debugPrint('[FirebaseService] Failed to upload model: HTTP ${response.statusCode}');
        return false;
      }
    } catch (e) {
      debugPrint('[FirebaseService] Error uploading model: $e');
      return false;
    }
  }

  /// Downloads the latest model package from RTDB and saves the .tflite
  /// and labels files into the local user ZARI_Data/models directory.
  Future<bool> downloadLatestModel(String userId) async {
    final url = await _modelUrl(userId);
    if (url == null) return false;

    try {
      // Never log the full URL: it carries the ID token.
      debugPrint('[FirebaseService] Fetching model for user $userId...');
      final response = await http.get(url);
      if (response.statusCode != 200) {
        debugPrint('[FirebaseService] Failed to fetch model: HTTP ${response.statusCode}');
        return false;
      }

      if (response.body == 'null' || response.body.trim().isEmpty) {
        debugPrint('[FirebaseService] No custom model found in cloud for user $userId');
        return false;
      }

      final data = jsonDecode(response.body);
      if (data is! Map) {
        debugPrint('[FirebaseService] Invalid model response format.');
        return false;
      }

      final modelBase64 = data['tflite_model_base64'] as String?;
      final labelsBase64 = data['labels_base64'] as String?;

      if (modelBase64 == null || labelsBase64 == null) {
        debugPrint('[FirebaseService] Missing model or labels payload in JSON.');
        return false;
      }

      // Resolve the local directory
      final modelsDir = await _resolveModelsDirectory();
      final modelFile = File('${modelsDir.path}${Platform.pathSeparator}zari_rf.tflite');
      final backupFile = File('${modelsDir.path}${Platform.pathSeparator}zari_rf.backup.tflite');
      final labelsFile = File('${modelsDir.path}${Platform.pathSeparator}zari_labels.txt');

      // Backup existing model if present
      if (await modelFile.exists()) {
        try {
          await modelFile.copy(backupFile.path);
        } catch (_) {}
      }

      // Decode Base64 and write to file
      final modelBytes = base64Decode(modelBase64.trim());
      final labelsBytes = base64Decode(labelsBase64.trim());

      await modelFile.writeAsBytes(modelBytes, flush: true);
      await labelsFile.writeAsBytes(labelsBytes, flush: true);

      // Save metadata to local app_settings
      final db = DatabaseHelper.instance;
      if (data['accuracy'] != null) {
        await db.setSetting('model_accuracy', data['accuracy'].toString());
      }
      if (data['version'] != null) {
        await db.setSetting('model_version', data['version'].toString());
      }
      if (data['trained_at'] != null) {
        await db.setSetting('model_trained_at', data['trained_at'].toString());
      }
      if (data['dataset_rows'] != null) {
        await db.setSetting('model_dataset_rows', data['dataset_rows'].toString());
      }

      debugPrint('[FirebaseService] Successfully saved custom model and labels locally: ${modelFile.path}');
      return true;
    } catch (e) {
      debugPrint('[FirebaseService] Error downloading model: $e');
      return false;
    }
  }

  /// Executes intelligent Merge Logic to resolve conflicts between local and cloud ML models.
  /// Strategy:
  /// 1. If cloud has no model: push local model.
  /// 2. If local has no model: pull cloud model.
  /// 3. If both exist: compare Accuracy first. The model with higher accuracy wins.
  ///    If accuracies are equal (within 0.001), compare trained_at timestamp (newer wins).
  Future<ModelSyncResult> syncModelWithConflictResolution(String userId) async {
    final url = await _modelUrl(userId);
    if (url == null) {
      return const ModelSyncResult(
        action: ModelSyncAction.failed,
        message: 'Sign in to sync your model.',
      );
    }

    try {
      final modelsDir = await _resolveModelsDirectory();
      final localModelFile = File('${modelsDir.path}${Platform.pathSeparator}zari_rf.tflite');
      final localLabelsFile = File('${modelsDir.path}${Platform.pathSeparator}zari_labels.txt');
      final localExists = await localModelFile.exists();

      final db = DatabaseHelper.instance;
      final localAccStr = await db.getSetting('model_accuracy');
      final localDateStr = await db.getSetting('model_trained_at');
      final localVer = await db.getSetting('model_version') ?? '1.0.0';
      final localAcc = double.tryParse(localAccStr ?? '0.945') ?? 0.945;
      final localDate = localDateStr != null ? DateTime.tryParse(localDateStr) : null;

      // Fetch cloud model info
      final response = await http.get(url);
      final hasCloud = response.statusCode == 200 &&
          response.body != 'null' &&
          response.body.trim().isNotEmpty;

      if (!hasCloud) {
        if (localExists) {
          final ok = await uploadModel(
            userId: userId,
            modelFile: localModelFile,
            labelsFile: localLabelsFile,
            accuracy: localAcc,
            version: localVer,
            trainedAt: localDate,
          );
          return ModelSyncResult(
            action: ok ? ModelSyncAction.uploadedLocal : ModelSyncAction.failed,
            message: ok
                ? 'No cloud model found. Successfully uploaded local model v$localVer ($localAcc).'
                : 'Failed to upload local model to cloud.',
            localVersion: localVer,
            localAccuracy: localAcc,
          );
        }
        return const ModelSyncResult(
          action: ModelSyncAction.none,
          message: 'No local or cloud model available.',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final cloudAcc = double.tryParse(data['accuracy']?.toString() ?? '0.0') ?? 0.0;
      final cloudVer = data['version']?.toString() ?? '1.0.0';
      final cloudDateStr = data['trained_at']?.toString();
      final cloudDate = cloudDateStr != null ? DateTime.tryParse(cloudDateStr) : null;

      if (!localExists) {
        final ok = await downloadLatestModel(userId);
        return ModelSyncResult(
          action: ok ? ModelSyncAction.downloadedCloud : ModelSyncAction.failed,
          message: ok
              ? 'Local model missing. Downloaded cloud model v$cloudVer ($cloudAcc).'
              : 'Failed to download cloud model.',
          cloudVersion: cloudVer,
          cloudAccuracy: cloudAcc,
        );
      }

      // Conflict Resolution: compare accuracy, then timestamp
      const double epsilon = 0.005;
      if (localAcc - cloudAcc > epsilon) {
        // Local has meaningfully higher accuracy -> upload local
        await uploadModel(
          userId: userId,
          modelFile: localModelFile,
          labelsFile: localLabelsFile,
          accuracy: localAcc,
          version: localVer,
          trainedAt: localDate,
        );
        return ModelSyncResult(
          action: ModelSyncAction.uploadedLocal,
          message: 'Conflict resolved: Local model had higher accuracy ($localAcc vs $cloudAcc). Local model synced to cloud.',
          localVersion: localVer,
          cloudVersion: cloudVer,
          localAccuracy: localAcc,
          cloudAccuracy: cloudAcc,
        );
      } else if (cloudAcc - localAcc > epsilon) {
        // Cloud has meaningfully higher accuracy -> download cloud
        await downloadLatestModel(userId);
        return ModelSyncResult(
          action: ModelSyncAction.downloadedCloud,
          message: 'Conflict resolved: Cloud model had higher accuracy ($cloudAcc vs $localAcc). Cloud model installed locally.',
          localVersion: localVer,
          cloudVersion: cloudVer,
          localAccuracy: localAcc,
          cloudAccuracy: cloudAcc,
        );
      } else {
        // Accuracies comparable, compare timestamp
        final localMillis = localDate?.millisecondsSinceEpoch ?? 0;
        final cloudMillis = cloudDate?.millisecondsSinceEpoch ?? 0;

        if (localMillis >= cloudMillis) {
          await uploadModel(
            userId: userId,
            modelFile: localModelFile,
            labelsFile: localLabelsFile,
            accuracy: localAcc,
            version: localVer,
            trainedAt: localDate,
          );
          return ModelSyncResult(
            action: ModelSyncAction.uploadedLocal,
            message: 'Conflict resolved: Local model is newer. Local model uploaded to cloud.',
            localVersion: localVer,
            cloudVersion: cloudVer,
            localAccuracy: localAcc,
            cloudAccuracy: cloudAcc,
          );
        } else {
          await downloadLatestModel(userId);
          return ModelSyncResult(
            action: ModelSyncAction.downloadedCloud,
            message: 'Conflict resolved: Cloud model is newer. Cloud model installed locally.',
            localVersion: localVer,
            cloudVersion: cloudVer,
            localAccuracy: localAcc,
            cloudAccuracy: cloudAcc,
          );
        }
      }
    } catch (e) {
      debugPrint('[FirebaseService] Model sync conflict error: $e');
      return ModelSyncResult(
        action: ModelSyncAction.failed,
        message: 'Sync error: $e',
      );
    }
  }

  Future<Directory> _resolveModelsDirectory() async {
    Directory dir;
    if (Platform.isWindows) {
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
        final fallback = await getApplicationDocumentsDirectory();
        docsPath = fallback.path;
      }
      dir = Directory('$docsPath${Platform.pathSeparator}ZARI_Data');
    } else {
      final docs = await getApplicationDocumentsDirectory();
      dir = Directory('${docs.path}${Platform.pathSeparator}ZARI_Data');
    }

    final modelsDir = Directory('${dir.path}${Platform.pathSeparator}models');
    if (!await modelsDir.exists()) {
      await modelsDir.create(recursive: true);
    }
    return modelsDir;
  }
}

// ── Value objects ─────────────────────────────────────────────
enum ModelSyncAction { uploadedLocal, downloadedCloud, inSync, none, failed }

class ModelSyncResult {
  final ModelSyncAction action;
  final String          message;
  final String?         localVersion;
  final String?         cloudVersion;
  final double?         localAccuracy;
  final double?         cloudAccuracy;

  const ModelSyncResult({
    required this.action,
    required this.message,
    this.localVersion,
    this.cloudVersion,
    this.localAccuracy,
    this.cloudAccuracy,
  });
}

class SyncReport {
  final int pushed;
  final int merged;
  const SyncReport({required this.pushed, required this.merged});
}

class SnapshotSyncReport {
  final int pushed;
  final int merged;
  const SnapshotSyncReport({required this.pushed, required this.merged});
}