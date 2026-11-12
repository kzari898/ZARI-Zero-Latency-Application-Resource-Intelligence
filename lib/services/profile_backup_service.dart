// ============================================================
//  services/profile_backup_service.dart  –  spec FR4.2
//  Encrypted backup of the user's profile + settings in Firebase.
//
//  The data is encrypted ON THIS PC before it is sent:
//    key   = PBKDF2-HMAC-SHA256(password, salt, 150 000 rounds, 256 bit)
//    data  = AES-256-GCM(key, random 96-bit nonce)
//  Only the salt, nonce, ciphertext and MAC are stored, in
//  users/{uid}/private/profile_backup (owner-only Firestore rule).
//  Firebase never sees the password or the key, so nobody but the user
//  can read the backup. The key is derived when the user signs in (the
//  only time the password is available) and kept locally; signing in on
//  another PC derives the same key from the same password + stored salt.
// ============================================================

import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import 'sqlite_service.dart';

class EncryptedBlob {
  final List<int> salt, nonce, cipherText, mac;
  final int iterations;
  const EncryptedBlob({
    required this.salt,
    required this.nonce,
    required this.cipherText,
    required this.mac,
    required this.iterations,
  });

  Map<String, dynamic> toMap() => {
        'v': 1,
        'alg': 'AES-256-GCM',
        'kdf': 'PBKDF2-HMAC-SHA256',
        'iterations': iterations,
        'salt': base64Encode(salt),
        'nonce': base64Encode(nonce),
        'ciphertext': base64Encode(cipherText),
        'mac': base64Encode(mac),
      };

  factory EncryptedBlob.fromMap(Map<String, dynamic> m) => EncryptedBlob(
        salt: base64Decode(m['salt'] as String),
        nonce: base64Decode(m['nonce'] as String),
        cipherText: base64Decode(m['ciphertext'] as String),
        mac: base64Decode(m['mac'] as String),
        iterations: (m['iterations'] as num).toInt(),
      );
}

/// Pure crypto helpers (unit-tested; no Firebase).
class BackupCrypto {
  static const int iterations = 150000;
  static final _aes = AesGcm.with256bits();

  static List<int> randomBytes(int n) {
    final r = Random.secure();
    return List<int>.generate(n, (_) => r.nextInt(256));
  }

  static Future<List<int>> deriveKey(String password, List<int> salt, {int rounds = iterations}) async {
    final kdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: rounds, bits: 256);
    final key = await kdf.deriveKeyFromPassword(password: password, nonce: salt);
    return key.extractBytes();
  }

  static Future<EncryptedBlob> encryptJson(Map<String, dynamic> data, List<int> key, List<int> salt,
      {int rounds = iterations}) async {
    final nonce = randomBytes(12);
    final box = await _aes.encrypt(utf8.encode(jsonEncode(data)), secretKey: SecretKey(key), nonce: nonce);
    return EncryptedBlob(salt: salt, nonce: nonce, cipherText: box.cipherText, mac: box.mac.bytes, iterations: rounds);
  }

  /// Throws [SecretBoxAuthenticationError] when the key is wrong or the data was changed.
  static Future<Map<String, dynamic>> decryptJson(EncryptedBlob blob, List<int> key) async {
    final clear = await _aes.decrypt(
      SecretBox(blob.cipherText, nonce: blob.nonce, mac: Mac(blob.mac)),
      secretKey: SecretKey(key),
    );
    return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
  }
}

class ProfileBackupService {
  ProfileBackupService._();
  static final instance = ProfileBackupService._();

  static String _keySetting(String uid) => 'backup_key_$uid';
  static String _saltSetting(String uid) => 'backup_salt_$uid';

  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection('private').doc('profile_backup');

  /// Call right after a successful sign-in / sign-up / password change.
  Future<void> rememberKey(String uid, String password) async {
    try {
      List<int>? salt;
      try {
        final snap = await _doc(uid).get();
        final s = snap.data()?['salt'];
        if (s is String) salt = base64Decode(s);
      } catch (_) {/* offline: use the local salt or make one */}
      final db = DatabaseHelper.instance;
      final localSalt = await db.getSetting(_saltSetting(uid));
      salt ??= localSalt != null ? base64Decode(localSalt) : BackupCrypto.randomBytes(16);
      final key = await BackupCrypto.deriveKey(password, salt);
      await db.setSetting(_saltSetting(uid), base64Encode(salt));
      await db.setSetting(_keySetting(uid), base64Encode(key));
    } catch (e) {
      debugPrint('[ProfileBackup] Could not derive backup key: $e');
    }
  }

  Future<bool> hasKey(String uid) async => await DatabaseHelper.instance.getSetting(_keySetting(uid)) != null;

  /// Encrypts [data] locally and uploads it. Returns false when no key is available (sign in again).
  Future<bool> backup(String uid, Map<String, dynamic> data) async {
    final db = DatabaseHelper.instance;
    final k = await db.getSetting(_keySetting(uid));
    final s = await db.getSetting(_saltSetting(uid));
    if (k == null || s == null) return false;
    final blob = await BackupCrypto.encryptJson(data, base64Decode(k), base64Decode(s));
    await _doc(uid).set({...blob.toMap(), 'updated_at': FieldValue.serverTimestamp()});
    return true;
  }

  /// Downloads and decrypts the backup (null when there is none or no key).
  Future<Map<String, dynamic>?> restore(String uid) async {
    final k = await DatabaseHelper.instance.getSetting(_keySetting(uid));
    if (k == null) return null;
    final snap = await _doc(uid).get();
    final m = snap.data();
    if (m == null || m['ciphertext'] == null) return null;
    return BackupCrypto.decryptJson(EncryptedBlob.fromMap(m), base64Decode(k));
  }

  /// When the last encrypted backup was uploaded (null if never).
  Future<DateTime?> lastBackupAt(String uid) async {
    try {
      final t = (await _doc(uid).get()).data()?['updated_at'];
      return t is Timestamp ? t.toDate() : null;
    } catch (_) {
      return null;
    }
  }
}
