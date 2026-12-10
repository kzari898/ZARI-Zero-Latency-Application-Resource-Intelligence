// ============================================================
//  services/profile_service.dart  – v3
//  Profile data keyed per-user by Firebase UID.
//  Includes Full Name, Nickname, Working Hours, & ZARI Preferences.
// ============================================================

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_class.dart';
import 'app_prefs_service.dart';
import 'firebase_service.dart';
import 'sqlite_service.dart';

// ── SharedPreferences keys (prefixed with UID) ───────────────
String _kFullName(String uid)             => 'zari_${uid}_full_name';
String _kNickname(String uid)             => 'zari_${uid}_nickname';
String _kLegacyName(String uid)           => 'zari_${uid}_name';
String _kAge(String uid)                  => 'zari_${uid}_age';
String _kBio(String uid)                  => 'zari_${uid}_bio';
String _kPhotoPath(String uid)            => 'zari_${uid}_photo';
String _kOnboarded(String uid)            => 'zari_${uid}_onboarded';
String _kWorkStart(String uid)            => 'zari_${uid}_work_start';
String _kWorkEnd(String uid)              => 'zari_${uid}_work_end';
String _kPredAssist(String uid)           => 'zari_${uid}_pred_assist';
String _kAppPreload(String uid)           => 'zari_${uid}_app_preload';
String _kContextAware(String uid)         => 'zari_${uid}_context_aware';

// ── Model ─────────────────────────────────────────────────────
class UserProfile {
  final String  fullName;
  final String  nickname;
  final int?    age;
  final String  bio;
  final String? photoPath;
  final bool    onboarded;
  final String  workStartTime;   // e.g. "09:00"
  final String  workEndTime;     // e.g. "18:00"
  final bool    predictionAssistance;
  final bool    appPreloading;
  final bool    contextAwareness;
  /// SRS user class; null until chosen (shown as General User).
  final UserClass? userClass;

  const UserProfile({
    this.fullName = '',
    this.nickname = '',
    this.age,
    this.bio = '',
    this.photoPath,
    this.onboarded = false,
    this.workStartTime = '09:00',
    this.workEndTime = '18:00',
    this.predictionAssistance = true,
    this.appPreloading = true,
    this.contextAwareness = true,
    this.userClass,
  });

  /// Backward-compatible primary display name
  String get name => nickname.isNotEmpty ? nickname : fullName;

  /// Combined formatted display name
  String get displayNameWithNickname {
    if (fullName.isNotEmpty && nickname.isNotEmpty && fullName != nickname) {
      return '$fullName ($nickname)';
    }
    return name;
  }

  UserProfile copyWith({
    String? fullName,
    String? nickname,
    int? age,
    String? bio,
    String? photoPath,
    bool? onboarded,
    String? workStartTime,
    String? workEndTime,
    bool? predictionAssistance,
    bool? appPreloading,
    bool? contextAwareness,
    UserClass? userClass,
  }) => UserProfile(
    fullName:             fullName             ?? this.fullName,
    nickname:             nickname             ?? this.nickname,
    age:                  age                  ?? this.age,
    bio:                  bio                  ?? this.bio,
    photoPath:            photoPath            ?? this.photoPath,
    onboarded:            onboarded            ?? this.onboarded,
    workStartTime:        workStartTime        ?? this.workStartTime,
    workEndTime:          workEndTime          ?? this.workEndTime,
    predictionAssistance: predictionAssistance ?? this.predictionAssistance,
    appPreloading:        appPreloading        ?? this.appPreloading,
    contextAwareness:     contextAwareness     ?? this.contextAwareness,
    userClass:            userClass            ?? this.userClass,
  );

  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'nickname': nickname,
    'age': age,
    'bio': bio,
    'photoPath': photoPath,
    'onboarded': onboarded,
    'workStartTime': workStartTime,
    'workEndTime': workEndTime,
    'predictionAssistance': predictionAssistance,
    'appPreloading': appPreloading,
    'contextAwareness': contextAwareness,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final legacyName = json['name'] as String? ?? '';
    final fullName = (json['fullName'] as String?)?.isNotEmpty == true
        ? json['fullName'] as String
        : legacyName;
    final nickname = (json['nickname'] as String?)?.isNotEmpty == true
        ? json['nickname'] as String
        : (fullName.isNotEmpty ? fullName : legacyName);

    return UserProfile(
      fullName:             fullName,
      nickname:             nickname,
      age:                  json['age'] as int?,
      bio:                  json['bio'] as String? ?? '',
      photoPath:            json['photoPath'] as String?,
      onboarded:            json['onboarded'] as bool? ?? false,
      workStartTime:        json['workStartTime'] as String? ?? '09:00',
      workEndTime:          json['workEndTime'] as String? ?? '18:00',
      predictionAssistance: json['predictionAssistance'] as bool? ?? true,
      appPreloading:        json['appPreloading'] as bool? ?? true,
      contextAwareness:     json['contextAwareness'] as bool? ?? true,
    );
  }
}

// ── Provider ──────────────────────────────────────────────────
final profileServiceProvider =
    AsyncNotifierProvider<ProfileNotifier, UserProfile>(
  ProfileNotifier.new,
);

class ProfileNotifier extends AsyncNotifier<UserProfile> {
  @override
  Future<UserProfile> build() async {
    // React directly to auth state changes so profile updates immediately on login/logout/switch
    final authState = ref.watch(authStateProvider);
    final user = authState.value ?? ref.watch(firebaseServiceProvider).currentUser;
    final uid = user?.uid;
    if (uid == null) return const UserProfile();
    return _load(uid);
  }

  /// Explicitly resets in-memory profile to empty defaults
  void reset() {
    state = const AsyncData(UserProfile());
  }

  Future<UserProfile> _load(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final legacyName = prefs.getString(_kLegacyName(uid)) ?? '';
    final fullName   = prefs.getString(_kFullName(uid)) ?? (legacyName.isNotEmpty ? legacyName : '');
    final nickname   = prefs.getString(_kNickname(uid)) ?? (legacyName.isNotEmpty ? legacyName : '');

    return UserProfile(
      fullName:             fullName,
      nickname:             nickname,
      age:                  prefs.getInt(_kAge(uid)),
      bio:                  prefs.getString(_kBio(uid)) ?? '',
      photoPath:            prefs.getString(_kPhotoPath(uid)),
      onboarded:            prefs.getBool(_kOnboarded(uid)) ?? false,
      workStartTime:        prefs.getString(_kWorkStart(uid)) ?? '09:00',
      workEndTime:          prefs.getString(_kWorkEnd(uid)) ?? '18:00',
      predictionAssistance: prefs.getBool(_kPredAssist(uid)) ?? true,
      appPreloading:        prefs.getBool(_kAppPreload(uid)) ?? true,
      contextAwareness:     prefs.getBool(_kContextAware(uid)) ?? true,
      userClass:            await _loadRole(uid),
    );
  }

  static Future<UserClass?> _loadRole(String uid) async {
    try {
      final role = await DatabaseHelper.instance.getUserRole(uid);
      return role == null ? null : UserClass.parse(role);
    } catch (e) {
      debugPrint('[Profile] Could not read user class: $e');
      return null;
    }
  }

  /// Saves the user's class (zari_local.db user_profile.role + Firestore users/{uid}.role)
  /// and applies its presets to the settings the engine uses.
  Future<void> setUserClass(UserClass c) async {
    final firebase = ref.read(firebaseServiceProvider);
    final uid = firebase.currentUser?.uid;
    if (uid == null) return;
    await DatabaseHelper.instance.setUserRole(uid, c.id);
    await ref.read(appPrefsProvider.notifier).applyUserClass(c);
    final current = state.value ?? await _load(uid);
    state = AsyncData(current.copyWith(userClass: c));
    // Cloud copy: best effort, the local row is the one the app uses.
    unawaited(firebase.saveUserRole(uid, c.id).timeout(const Duration(seconds: 10))
        .catchError((Object e) => debugPrint('[Profile] User class not synced: $e')));
  }

  Future<void> save({
    String? fullName,
    String? nickname,
    String? name, // legacy support
    int? age,
    String? bio,
    String? photoPath,
    bool? onboarded,
    String? workStartTime,
    String? workEndTime,
    bool? predictionAssistance,
    bool? appPreloading,
    bool? contextAwareness,
  }) async {
    final firebase = ref.read(firebaseServiceProvider);
    final uid = firebase.currentUser?.uid;
    if (uid == null) return;

    final prefs   = await SharedPreferences.getInstance();
    // Always load the baseline profile explicitly for THIS uid from disk
    final current = await _load(uid);

    final effFullName = fullName ?? name ?? current.fullName;
    final effNickname = nickname ?? name ?? current.nickname;

    final updated = current.copyWith(
      fullName:             effFullName,
      nickname:             effNickname,
      age:                  age                  ?? current.age,
      bio:                  bio                  ?? current.bio,
      photoPath:            photoPath            ?? current.photoPath,
      onboarded:            onboarded            ?? current.onboarded,
      workStartTime:        workStartTime        ?? current.workStartTime,
      workEndTime:          workEndTime          ?? current.workEndTime,
      predictionAssistance: predictionAssistance ?? current.predictionAssistance,
      appPreloading:        appPreloading        ?? current.appPreloading,
      contextAwareness:     contextAwareness     ?? current.contextAwareness,
    );

    if (fullName != null) await prefs.setString(_kFullName(uid), fullName);
    if (nickname != null) await prefs.setString(_kNickname(uid), nickname);
    if (effNickname.isNotEmpty) await prefs.setString(_kLegacyName(uid), effNickname);

    if (age != null) await prefs.setInt(_kAge(uid), age);
    if (bio != null) await prefs.setString(_kBio(uid), bio);
    if (photoPath != null) {
      if (photoPath.isEmpty) {
        await prefs.remove(_kPhotoPath(uid));
      } else {
        await prefs.setString(_kPhotoPath(uid), photoPath);
      }
    }
    if (onboarded != null) await prefs.setBool(_kOnboarded(uid), onboarded);
    if (workStartTime != null) await prefs.setString(_kWorkStart(uid), workStartTime);
    if (workEndTime != null) await prefs.setString(_kWorkEnd(uid), workEndTime);
    if (predictionAssistance != null) await prefs.setBool(_kPredAssist(uid), predictionAssistance);
    if (appPreloading != null) await prefs.setBool(_kAppPreload(uid), appPreloading);
    if (contextAwareness != null) await prefs.setBool(_kContextAware(uid), contextAwareness);

    // Sync displayName to Firebase
    final disp = effNickname.isNotEmpty ? effNickname : effFullName;
    if (disp.isNotEmpty) {
      try {
        await firebase.currentUser?.updateDisplayName(disp);
      } catch (_) {}
    }

    state = AsyncData(updated);
  }

  /// Builds a circular avatar widget (photo file or gradient initial)
  Widget buildAvatar(double radius, String fallback) {
    final profile = state.value;
    if (profile?.photoPath != null && profile!.photoPath!.isNotEmpty) {
      final f = File(profile.photoPath!);
      if (f.existsSync()) {
        return CircleAvatar(
          radius: radius,
          backgroundImage: FileImage(f),
        );
      }
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF2B72E0),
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
