---
title: Actionable toasts (open app / open all / pick one), notification switch, Gun detection, heavy-app pre-launch, auto inference
status: done
created: 2026-11-13
updated: 2026-11-13
area: backend
---
## Request
Fix the engine ignoring the notifications switch; tapping the toast opens the app; with 2+ preloaded apps show a technical toast that offers "open all" or one app by name; remove RUN INFERENCE (automatic); predict whether apps are open or not; Gun shows "not installed" but is at E:\Games\Gun\...; make heavy apps (Android Studio) start fast; explain when predictions happen.

## Actions
- New ZariBackend/ToastLauncher.cs: toast XML (1 app: tap/button opens it; 2+ apps: "Open all (N)" + one button per app, max 5 buttons), technical text (P(next), model + verifier, MB in file cache), zari: URI scheme + AUMID registered in HKCU, `--open` handler opens only apps listed in Documents\ZARI_Data\toast_offers.json (no arbitrary launches from web links). Shown via powershell -EncodedCommand.
- ZARIActionEngine: one NotifyReady toast per plan (trigger: fresh warm >= min confidence, 30 min per-app cooldown; obeys prediction_notifications + gaming snooze); removed the 30 s BlockIfUnsafe sleep (and the dead method in ResourceSafetyGuard).
- LaunchBenchmark.StartApp shared launcher (Store apps via shell:AppsFolder).
- Program.cs: `--open` CLI, ToastLauncher.Register at startup, predictions no longer skipped when no user app is open (snapshots still only with apps), model/verifier names passed to the toast.
- PreloadSettings: prediction_notifications (new), prelaunch_heavy_apps default true. HeavyAppPrelauncher: pinned picks qualify (verifier picks do not).
- AppLocator: exe path via QueryFullProcessImageName (works for elevated processes, e.g. old games).
- Flutter: backendSettingsJson sends prediction_notifications; prelaunchHeavyApps default on; settings subtitle; EngineStatus parses prediction.top; inference screen: RUN INFERENCE removed, shows the engine's live prediction (in-app model only when the engine is not running).
- Tests: new ToastLauncherTests (5), InstalledAppsTests pinned/verifier rule, engine_link_test keys. C# 71/71, Flutter 77/77, flutter analyze clean, dotnet build -warnaserror clean.
- Deployed: published single-file engine to C:\ZARI (previous kept as C:\ZARI\ZariBackend.prev.exe), seeded app_paths.json gun -> E:\Games\Gun\GUN.2005\GUN.2005\Gun\Gun.exe (real path; the .zip is a separate file), set prediction_notifications/prelaunch_heavy_apps in zari_settings.json, restarted engine (pid 18168). Verified: zari: handler registered, Gun "installed", unavailable list empty, handler refuses a non-offered app (exit 1), demo 2-app toast shown.

## Outcome
Done and live. Tap behaviour on the real toast not verified by me (needs the user's click).

## Follow-ups
- Session-0 engine (pid 3940) = scheduled task \ZariIntelligenceEngine (SYSTEM, wscript D:\ZariEngine\run_zari.vbs -> D:\ZariEngine\ZariBackend.exe, no loop). Gave the user admin cmd commands: schtasks /Change /TN "ZariIntelligenceEngine" /Disable + taskkill /F /FI "SESSION eq 0" /IM ZariBackend.exe. Not run by me (needs admin).
- Gun is not in the gaming-mode game list (detection uses names like *game, known exes).
- Rebuild the Flutter app for the inference-screen and settings changes.
- Deployed exe predates the dead-method removal (no behaviour difference).
