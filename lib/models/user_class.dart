// ============================================================
//  models/user_class.dart
//  The three SRS user classes and the settings each one presets.
//  Chosen in onboarding (after Age) or Settings → General; stored in
//  zari_local.db (user_profile.role) and Firestore users/{uid}.role.
//  The presets go through AppPrefs / Safety settings, so the user can
//  still change any of them afterwards.
// ============================================================

import 'package:flutter/material.dart';

enum UserClass {
  general('general', 'General User', 'General User',
      'Balanced automatic pre-loading for browsing, study, and office work', Icons.person_outline_rounded,
      predictionMode: 'smart', minChance: 0.10, maxPreloadApps: 3,
      prelaunchHeavyApps: false, gamingModeAuto: false, ramThresholdPct: 80),
  developer('developer', 'Power User / Developer', 'Developer',
      'Aggressive pre-loading and hidden Java IDE pre-launch for heavy development tools', Icons.code_rounded,
      predictionMode: 'smart', minChance: 0.10, maxPreloadApps: 5,
      prelaunchHeavyApps: true, gamingModeAuto: false, ramThresholdPct: 85),
  gamer('gamer', 'Gamer', 'Gamer',
      'Strict high-confidence pre-loading with conservative RAM limits and automatic gaming mode',
      Icons.sports_esports_outlined,
      predictionMode: 'strict', minConfidence: 0.85, maxPreloadApps: 2,
      prelaunchHeavyApps: false, gamingModeAuto: true, ramThresholdPct: 75);

  const UserClass(this.id, this.title, this.badge, this.description, this.icon, {
    required this.predictionMode,
    this.minChance,
    this.minConfidence,
    required this.maxPreloadApps,
    required this.prelaunchHeavyApps,
    required this.gamingModeAuto,
    required this.ramThresholdPct,
  });

  /// Stored value: 'general' | 'developer' | 'gamer'.
  final String id;
  final String title, badge, description;
  final IconData icon;

  // Presets (null = this class leaves that setting as it is).
  final String predictionMode;
  final double? minChance;
  final double? minConfidence;
  final int maxPreloadApps;
  final bool prelaunchHeavyApps;
  final bool gamingModeAuto;
  final double ramThresholdPct;

  /// Unknown or missing values fall back to General User.
  static UserClass parse(String? id) => values.firstWhere((c) => c.id == id, orElse: () => general);
}
