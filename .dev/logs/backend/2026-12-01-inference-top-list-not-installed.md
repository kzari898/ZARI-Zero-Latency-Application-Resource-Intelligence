---
title: Inference list showed not-installed apps; heavy apps un-minimise; fresh release
status: done
created: 2026-12-01
updated: 2026-12-01
area: backend
---
## Request
1. On another laptop the inference screen showed Spotify although it is not installed there. Fixed in the release?
2. Heavy (pre-launched) apps must stay minimised until the user brings them up. Then rebuild the release to copy to the other laptop.

## Actions
- Read InstalledApps.cs, Program.cs, PredictionEngine.ToResult, PreloadPlanner, HeavyAppPrelauncher.cs, ToastLauncher.cs, feature_inference_screen.dart, flutter_window.cpp (resumePreloadedApp), scripts/build_windows_release.ps1.
- Cause 1: ToResult re-ranked the top-3 list ("top" in engine status, shown on the inference screen) without the not-installed/blacklist exclusions that the picks use.
  Fix: PreloadPlan gets `Top` (= the planner's own ranking, first 3); ToResult(primary, plan) uses it (dropped its unused openApps arg). Callers in Program.cs and PredictNextApp updated.
- Cause 2: WindowGuard counted MINIMIZEEND (an IDE restoring its own window while loading) as "user took over" whenever there was any keyboard/mouse input in the last 1.5 s, so typing during the pre-launch handed the window over and it stayed on screen.
  Fix: WindowGuard.IsUserTakeover(evt, msSinceInput) = foreground switch only, input within 10 s (covers Start-menu/toast/ZARI-Open relaunch handoff). Self-restores are minimised again; on a real takeover a window the guard just minimised is restored.
- Tests: PreloadPlannerTests.Top_list_shown_on_inference_screen_hides_not_installed_apps; HeavyAppPrelauncherTests theory (5 rows) for IsUserTakeover.
- Note: a first test run reported 92/92 but the build had failed (the `--no-build` rerun used the old dll); corrected.
- `dotnet test ZariBackend.Tests`: 98/98. `dotnet build ZariBackend -warnaserror`: 0 warnings.
- scripts/build_windows_release.ps1 (via powershell.exe, output in scratchpad): windows-release/ZARI-windows.zip 53.9 MB, engine exe 2026-12-01 17:21.

## Outcome
Both fixed in source and in windows-release/ZARI-windows.zip. Flutter app unchanged (code.exe timestamp 11-27 is expected).

Deploy (user: "update the engine"):
- Stopped engine pid 9912; deleted old C:\ZARI\ZariBackend.prev.exe (11-29); renamed current (11-30) to ZariBackend.prev.exe; copied windows-release engine exe; started hidden (pid 8952, 17:24). Hash matches the release (DD2455E7EB01...).
- Live: zariengine.log predicting every ~30 s; engine_status.json top = android studio / spotify / task manager (all installed here; installed.unavailable empty).

## Follow-ups
- Not tested live with an Android Studio pre-launch (needs a pick >= 85%; current picks ~55-67%).
- Until the first installed-apps scan (~20 s after engine start) the list is not yet filtered.
- On the other laptop: unzip, run Install.bat (replaces engine + logon task).
- Not committed; say "push" to commit and merge to main.
