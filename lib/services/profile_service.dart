// ============================================================
//  services/profile_service.dart  – v2
//  Profile data keyed per-user by Firebase UID.
//  On auth change, reloads correct user's profile.
// ============================================================

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_service.dart';

// ── SharedPreferences keys (prefixed with UID) ───────────────
String _kName(String uid)     => 'zari_${uid}_name';
String _kAge(String uid)      => 'zari_${uid}_age';
String _kBio(String uid)      => 'zari_${uid}_bio';
String _kPhotoPath(String uid) => 'zari_${uid}_photo';
String _kOnboarded(String uid) => 'zari_${uid}_onboarded';

// ── Model ─────────────────────────────────────────────────────
class UserProfile {
  final String name;
  final int?   age;
  final String bio;
  final String? photoPath;
  final bool   onboarded;

  const UserProfile({
    this.name = '',
    this.age,
    this.bio = '',
    this.photoPath,
    this.onboarded = false,
  });

  UserProfile copyWith({
    String? name, int? age, String? bio,
    String? photoPath, bool? onboarded,
  }) => UserProfile(
    name:      name      ?? this.name,
    age:       age       ?? this.age,
    bio:       bio       ?? this.bio,
    photoPath: photoPath ?? this.photoPath,
    onboarded: onboarded ?? this.onboarded,
  );
}

// ── Provider ──────────────────────────────────────────────────
final profileServiceProvider =
    AsyncNotifierProvider<ProfileNotifier, UserProfile>(
  ProfileNotifier.new,
);

class ProfileNotifier extends AsyncNotifier<UserProfile> {
  @override
  Future<UserProfile> build() async {
    final firebase = ref.watch(firebaseServiceProvider);
    final uid = firebase.currentUser?.uid;
    if (uid == null) return const UserProfile();
    return _load(uid);
  }

  Future<UserProfile> _load(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return UserProfile(
      name:      prefs.getString(_kName(uid))      ?? '',
      age:       prefs.getInt(_kAge(uid)),
      bio:       prefs.getString(_kBio(uid))       ?? '',
      photoPath: prefs.getString(_kPhotoPath(uid)),
      onboarded: prefs.getBool(_kOnboarded(uid))   ?? false,
    );
  }

  Future<void> save({
    String? name, int? age, String? bio,
    String? photoPath, bool? onboarded,
  }) async {
    final firebase = ref.read(firebaseServiceProvider);
    final uid = firebase.currentUser?.uid;
    if (uid == null) return;

    final prefs   = await SharedPreferences.getInstance();
    final current = state.value ?? const UserProfile();
    final updated = current.copyWith(
      name: name, age: age, bio: bio,
      photoPath: photoPath, onboarded: onboarded,
    );

    if (name      != null && name.isNotEmpty) {
      await prefs.setString(_kName(uid), name);
    }
    if (age       != null) await prefs.setInt(_kAge(uid), age);
    if (bio       != null && bio.isNotEmpty) {
      await prefs.setString(_kBio(uid), bio);
    }
    if (photoPath != null) {
      await prefs.setString(_kPhotoPath(uid), photoPath);
    }
    if (onboarded != null) {
      await prefs.setBool(_kOnboarded(uid), onboarded);
    }

    // Sync displayName to Firebase
    if (name != null && name.isNotEmpty) {
      try {
        await firebase.currentUser?.updateDisplayName(name);
      } catch (_) {}
    }

    state = AsyncData(updated);
  }

  /// Builds a circular avatar widget (photo file or gradient initial)
  Widget buildAvatar(double radius, String fallback) {
    final profile = state.value;
    if (profile?.photoPath != null) {
      final f = File(profile!.photoPath!);
      if (f.existsSync()) {
        return CircleAvatar(
          radius: radius,
          backgroundImage: FileImage(f),
        );
      }
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF6C47FF),
      child: Text(
        fallback.isNotEmpty ? fallback[0].toUpperCase() : 'Z',
        style: TextStyle(
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}
