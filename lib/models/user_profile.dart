// ============================================================
//  models/user_profile.dart
// ============================================================

import 'package:equatable/equatable.dart';

enum UserRole { standard, admin, developer }

class UserProfile extends Equatable {
  final String uid;
  final String displayName;
  final String email;
  final UserRole role;
  final bool onboardingComplete;
  final DateTime createdAt;
  final Map<String, dynamic> surveyAnswers;
  final List<String> grantedPermissions;

  const UserProfile({
    required this.uid,
    required this.displayName,
    required this.email,
    this.role = UserRole.standard,
    this.onboardingComplete = false,
    required this.createdAt,
    this.surveyAnswers = const {},
    this.grantedPermissions = const [],
  });

  UserProfile copyWith({
    String? displayName,
    String? email,
    UserRole? role,
    bool? onboardingComplete,
    Map<String, dynamic>? surveyAnswers,
    List<String>? grantedPermissions,
  }) {
    return UserProfile(
      uid: uid,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      role: role ?? this.role,
      onboardingComplete: onboardingComplete ?? this.onboardingComplete,
      createdAt: createdAt,
      surveyAnswers: surveyAnswers ?? this.surveyAnswers,
      grantedPermissions: grantedPermissions ?? this.grantedPermissions,
    );
  }

  factory UserProfile.fromMap(Map<String, dynamic> m) => UserProfile(
    uid: m['uid'] as String,
    displayName: m['display_name'] as String,
    email: m['email'] as String,
    role: UserRole.values.firstWhere(
          (r) => r.name == (m['role'] as String? ?? 'standard'),
      orElse: () => UserRole.standard,
    ),
    onboardingComplete: m['onboarding_complete'] as bool? ?? false,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      m['created_at'] as int,
    ),
    surveyAnswers:
    Map<String, dynamic>.from(m['survey_answers'] as Map? ?? {}),
    grantedPermissions: List<String>.from(
      m['granted_permissions'] as List? ?? [],
    ),
  );

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'display_name': displayName,
    'email': email,
    'role': role.name,
    'onboarding_complete': onboardingComplete,
    'created_at': createdAt.millisecondsSinceEpoch,
    'survey_answers': surveyAnswers,
    'granted_permissions': grantedPermissions,
  };

  @override
  List<Object?> get props => [uid, email, onboardingComplete];
}
