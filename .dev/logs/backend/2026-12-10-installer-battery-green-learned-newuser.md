---
title: Installer choices, plugged-in battery rule, Green interval, Engine learned screen, blank model for new users, zombie check
status: done
created: 2026-12-10
updated: 2026-12-10
area: backend
---
## Request
1. Setup: browse for install folder, ask about a desktop icon, finish message saying setup is done, data is in Documents (ZARI_Data), desktop icon per choice.
2. Safety: low battery (< 20%) should only stop ZARI when NOT charging.
3. Green Mode: Settings card picks the check interval (15 s default, 30, 45 s, 1, 2, 5 min); Green Mode screen shows the chosen value wherever 15 s was.
4. Logs: "Engine learned" button next to "Capture now" opens a new screen with what the model learned.
5. New user: no model, no predictions. Returning user (Documents\ZARI_Data still there after uninstall): learn from that data and predict.
6. (mid-task) Check the Zombie screen: does it catch zombies?

## Actions
- Installer: scripts/windows-installer/Install.ps1 rewritten (FolderBrowserDialog, Yes/No desktop icon, finish MessageBox with install path, Documents\ZARI_Data path, new vs returning text, icon choice; copies Documents\ZARI_Data\models\* into engine\models when a forest is there). Install.bat pauses only on failure. Uninstall.ps1 uses $PSScriptRoot (works for any install folder).
- scripts/build_windows_release.ps1: no longer copies assets/models into engine\models (new user starts blank).
- Battery: ZariBackend/ResourceSafetyGuard.cs BatteryRule (blocks only when !onAc); lib/services/system_monitor.dart safetyReasonFor(pluggedIn:); safety_monitor_screen.dart rule text/detail; test/safety_rule_test.dart new case.
- Green interval: lib/services/green_mode_service.dart greenIntervalProvider (db key green_mode_interval_s, choices 15/30/45/60/120/300); app_prefs_service publishes green_interval_s; settings_screen dropdown + subtitle; green_mode_screen, profile_screen, assistant_service show the chosen value. Engine: PreloadSettings.GreenIntervalSeconds (clamped 15..300), GreenModeManager.GreenIntervalSeconds, Program.cs applies it. Test in SettingsAndProbesTests.
- Engine learned: new lib/screens/logs/engine_learned_screen.dart (model facts from training_status, apps learned, weekday/weekend x 6 times pattern); route /logs/engine-learned; button in logs_screen; old "What the model has learned" card removed from Logs. TFLiteInferenceService.appLabels getter.
- New user: tflite_inference.dart on Windows no longer falls back to the bundled (developer's) model; inference screen shows "Still learning your habits" and predicts nothing. Engine Program.cs: no model (Frequency) -> no predictions ("learning your habits"), and the 24 h retrain check trains straight away when there is no model.
- Zombie check: scratchpad test (frozen WinForms window via Thread.Sleep + P/Invoke probe). Real window: visible + IsHungAppWindow = true -> caught. Also found dwm.exe "Ghost" copy reads as hung -> could flag dwm.exe. Fix in windows/runner/flutter_window.cpp: skip class "Ghost" windows.
- Ran: flutter analyze (no issues), flutter test (104 pass), dotnet test (101 pass), dotnet build, flutter build windows, build_windows_release.ps1 (first run hit a transient lock on windows-release; retry fine).

## Outcome
- exe/ZARI-Setup.exe and windows-release/ZARI-windows.zip rebuilt (53.5 MB, 2026-12-10); engine\models in the package is empty.
- Installer not run on this PC (would re-point the live engine task); dialogs only parse-checked.

## Follow-ups
- Training needs Python 3 + numpy/pandas/scikit-learn/tensorflow on the user's PC; without it a new user never gets a model (installer warns).
- New user gets a model only after >= 200 usable rows; the no-model retrain check runs 5 min after engine start, then every 24 h.
- Zombie rule still needs CPU < 1%: a frozen app that spins the CPU is not flagged (by design, "stuck, not busy"). Engine-side ManageAppState zombie kill (< 1 MB working set) practically never fires.
- Not committed or pushed.
