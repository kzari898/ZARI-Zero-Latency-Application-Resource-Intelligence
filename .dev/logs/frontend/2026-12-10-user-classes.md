---
title: SRS user classes (General User, Power User / Developer, Gamer): select, store, show, enforce
status: done
created: 2026-12-10
updated: 2026-12-10
area: frontend
---
## Request
Implement the three SRS user classes across the Flutter app and the C# engine: onboarding step after Age,
role stored in SQLite (user_profile.role) + Firestore users/{uid}, presets published to zari_settings.json
(still overridable), Profile badge, Settings selector, engine parses user_role / gaming_mode_auto, gaming mode
obeys gaming_mode_auto, role in engine_status.json, tests on both sides.

## Actions
- New lib/models/user_class.dart: enum UserClass (id, title, badge, description, icon, presets); parse() -> general.
- lib/services/app_prefs_service.dart: AppPrefs.userRole + gamingModeAuto (keys user_role, gaming_mode_auto; published
  to the engine); AppPrefs.withUserClass(c); AppPrefsNotifier.applyUserClass(c) (sets RAM limit via SafetySettings, then the rest).
- lib/services/sqlite_service.dart: DB v5, table user_profile(uid PK, role, updated_at); getUserRole / setUserRole.
  (There was no UserProfile table: profile fields live in SharedPreferences.)
- lib/services/firebase_service.dart: saveUserRole(uid, role) -> users/{uid} {role} merge (rules already allow own doc).
- lib/services/profile_service.dart: UserProfile.userClass (loaded from user_profile); setUserClass(c): SQLite row,
  presets, state, Firestore (best effort, 10 s timeout).
- lib/screens/profile/profile_onboarding.dart: new step 4 "Select Your Profile Type" (3 cards, required); permissions
  moved to 5-8, welcome to 9; saves the class on finish.
- Profile screen: class chip after age. Settings → General: "User Profile Class" dropdown (re-applies presets, snackbar);
  Gaming section: "Automatic Gaming Mode" switch (manual override of the new preset).
- Engine: PreloadSettings user_role (normalised, unknown/missing -> general) and gaming_mode_auto (default true =
  old behaviour); ZARIActionEngine.GamingModeAuto: game still detected/reported, booster only when on;
  Program.cs passes both; EngineStatus writes user_role.
- Tests: test/app_prefs_test.dart (4 tests), SettingsAndProbesTests (3 preset cases + 4 default cases).
- Layout check (temporary widget test, deleted): new step overflowed 55 px in the test font; tightened cards; fits at the
  real 532 px width (window min 1024).
- Results: flutter analyze clean, flutter test all pass (108), dotnet test 111 passed, engine Release build OK.

## Outcome
Done in code. Not in the installed app until the installer is rebuilt and run.

## Follow-ups
- Users who never pick a class show "General User" but keep their current settings (incl. automatic gaming mode on)
  until they choose one in Settings.
- Engine settings are per machine; signing in as another user with a different class does not re-apply presets.
- Not committed or pushed; installer not rebuilt.
