---
title: Remaining spec items, 50 °C limit, watchdog kill bug, real hit rate, RAM chart, frontend review
status: done
created: 2026-11-12
updated: 2026-11-12
area: backend
---
## Request
Do the remaining spec items; change the temperature limit from 40 to 50 °C; check that every part is connected; review the frontend; report the actual hit rate; make the dashboard RAM graph clear (looked like a straight line); then push.

## Findings
- Hit rate had never been measured: 136,143 engine predictions pending, 0 hits/misses ever. Cause: Startup\ZARI_Watchdog.vbs (v2) checked the heartbeat in %USERPROFILE%\Documents\ZARI_Data, but Documents is redirected to OneDrive, so it saw no fresh heartbeat and ran `taskkill /F /IM ZariBackend.exe` every 3 minutes (seen live: taskkill parent = the wscript watchdog). A 10-minute outcome window never completed; preload state was lost every 3 min. Open predictions were also lost on every restart.
- Flutter's own hit rate (94/106 = 89%) is inflated: a preload counted as "launched" when any new process of the app appeared (Edge/Chrome/VS Code spawn helpers constantly).
- CPU temperature on this PC: >= 50 °C in 99% of the last 3 days (>= 60 °C 68%, >= 70 °C 7%); Flutter's "temperature" was an estimate from CPU load.
- Engine loop read the temperature only after the safety guard passed, so once blocked it stayed blocked.
- Old DbContext concurrency errors in the log were from older builds (0 since the new engine).
- Engine seeded a demo schedule (Sun 20:00-23:00) that silently blocked predictions.
- Invented numbers still in the frontend: 94.5% accuracy when nothing scored (profile summary), 0.945 accuracy on model upload and in merge decisions.

## Actions
- Watchdog: scripts/ZARI_Watchdog.vbs uses shell.SpecialFolders("MyDocuments"); installed copy replaced (old copy in .dev/rough/engine-backup-2026-11-12/ZARI_Watchdog.v2-installed.vbs), watchdog restarted. Engine writes the heartbeat every tick. Exit diagnostics (engine_exit.log: unhandled/unobserved exceptions, process exit). PredictionOutcomeTracker.Restore + LocalDataManager.GetRecentPending: open predictions survive restarts.
- Temperature: default 50 °C (engine ResourceSafetyGuard + Flutter), user-adjustable (Safety Monitor slider, 30-80) and sent to the engine; Flutter Safety Monitor uses the engine's real sensor reading; probes now run before the guard; predictions continue while unsafe, only preloading pauses.
- Settings bridge (zari_settings.json) now also carries temp/battery thresholds, Green Mode, schedules, triggers, gaming switches; Flutter republishes on any of those changes (listenSelf in schedule/green/safety notifiers). Engine applies them each tick (GreenModeManager.ExternalState, PredictionScheduler.ExternalRules). Demo schedule seeding removed; seeded row deleted from zari.db.
- FR10.2 polling 3 s / 15 s; slow probes cached 30 s; ContextLogs <= every 30 s (triggers always), AppSnapshots 1/min, NotScored repeats not stored, console every 10-20 ticks. Engine CPU measured 1.3-2.8% (PER-2 <= 5%).
- FR3.1 trigger toggles (boot/unlock/audio) + FR3.3 real audio device (Core Audio IMMDeviceEnumerator, name from MMDevices registry: "Speakers (Realtek(R) Audio)"); old audiodg check removed. FR3.2 Windows Location Service probe every 30 min (status "no data" on this PC).
- FR7.2 gaming switches (snooze ZARI notifications, keep screen on); gaming detection now actually called each tick.
- FR2.1 RAM Managed (warmed + freed MB today, zombies) + FR7.1 pipeline: EngineStatus.cs writes engine_status.json every tick; Flutter engine_status_service.dart + dashboard "Background Engine" card (live, poll, CPU, hit rate, scored, RAM managed, CPU temp/limit, prediction + verifier, preload chips, blocked reason, location/audio/game/not-installed).
- FR8.1 SQLite stats + Optimize (keeps newest 500 rows/table, VACUUM) + engine daily maintenance (LocalDataManager.Maintain); FR8.2 "Execute Merge Logic" button; FR4.2 encrypted profile backup/restore (cryptography pkg: PBKDF2-HMAC-SHA256 150k + AES-256-GCM, key from password at sign-in, users/{uid}/private/profile_backup, re-key on password change).
- RAM chart: ram_history_service.dart (one sample per poll, 6 min, app-wide), y-range >= 10 points rounded to 5, time axis, 75% auto-clean line, tooltip, "steady" note.
- Flutter launch evaluation requires a new windowed process. Model description strings corrected; invented 94.5%/0.945 removed.
- Tests: C# 66/66 (new SettingsAndProbesTests, tracker restore), Flutter 77/77 (engine_link_test), Python 7/7; flutter analyze clean; dotnet build -warnaserror clean; flutter build windows --release ok. Engine redeployed to C:\ZARI (single file, 76.9 MB).

## Outcome
- Engine stable since the fix (no 3-minute restarts). First scored outcomes: engine DB 0 hits / 1 miss (edge), model_health forest 1/2, network 1/2. Not enough data for a hit rate yet.
- With the 50 °C limit, preloading is paused most of the time on this PC (CPU 54-65 °C).

- Pushed: secret scan clean; branch feature/engine-preload-spec-completion fast-forwarded into main (3c91365..ac98a9a) and pushed. GitHub CI run 43258316374: all 4 jobs passed. functions/.env still on disk (untracked).

## Follow-ups
- Open the Flutter app once so it publishes the new settings keys (schedules, thresholds, triggers) to the engine.
- Consider ~75 °C as the limit if preloading should run on this laptop.
- Check the hit rate after a day of normal use (dashboard card / engine_status.json).
- Session-0 engine (old, SYSTEM task) is gone now, but its scheduled task may start it again at boot (admin check).
