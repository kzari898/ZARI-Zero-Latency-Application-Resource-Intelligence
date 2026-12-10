---
title: Ship last-2-apps history (switch-trained forest); test dwell_sec + open-app flags on closed-app launches
status: done
created: 2026-12-10
updated: 2026-12-10
area: backend
---
## Request
Do the recommendation (Random Forest + last 2 apps), also add dwell_time_sec and open-app flags, evaluate top-1 / top-3
on closed-app launches (ZARI skips open apps), and check the results.

## Actions
- scripts/auto_retrain_service.py: load_switch_events reads ContextLogs.RunningApps; _switches adds prev_app_2, dwell_sec
  (replaces dwell_min), open_apps (kept apps open in the log row before the switch). build_features with prev_labels =
  14 context + one-hot prev_app + one-hot prev_app_2 (dwell/open left out: no gain). --switch-events help text updated.
- New model_comparison/closed_app_eval.py (+ results/closed_app_eval.md); README section. stacked_sequence.py uses dwell_sec.
- Engine: new ZariBackend/SwitchHistory.cs (live twin of _switches); FeatureVector.BuildWithHistory; ForestModel reads
  prev_app_labels and rejects a forest whose n_features != 14 + 2n; PredictionEngine.ScoreForest(raw, history);
  Program.cs observes the active app every tick and passes --switch-events to retraining.
- Tests: ZariBackend.Tests/SwitchHistoryTests.cs (linked SwitchHistory.cs), scripts/tests/test_switch_history.py (same sequence).
- Ran: python unittest 17 OK, dotnet test 103 passed, dotnet build OK; real retrain --switch-events --no-sync into scratchpad
  (668 rows, 8 apps, top-1 70.9 % / top-3 85.7 % on all switches, after-app baseline 62.3 %); new engine --check-model on it:
  forest + network loaded, parity OK. Rebuilt exe/ZARI-Setup.exe.

## Outcome
Closed-app launches (214 of 668 switches): snapshot model 43.9 % / 42.9 % top-1 (newest week / rolling) -> shipped
switch forest + last 2 apps 50.9 % / 51.6 %; top-3 63.2 % / 71.2 % -> 78.9 % / 79.9 %. dwell_sec and open flags: no gain.

### Install (user: "closed zari do whats need to be done")
- Rebuilt exe/ZARI-Setup.exe 04:43 (packaged script has prev_app_2; engine\models empty).
- Found: live engine runs from C:\ZARI\ZariBackend.exe, started by Startup\ZARI_Collector.lnk (not removed by the installer:
  it only removes ZARI_BackgroundCollector.lnk) -> after install, two engines at next logon. Plan: rename that shortcut to .disabled.
- Last training 2026-12-10 02:32 -> the weekly check would not retrain for 7 days; plan: run the installed script with
  --switch-events --model-dir <install>\engine\models after install.
- Launched the installer from a background shell: it exited without unpacking (window likely not shown). Verified the exe unpacks
  fine with /Q /C /T (setup.cmd + zip). Asked the user to double-click exe\ZARI-Setup.exe themselves.

- User then installed the 04:43 build to %LOCALAPPDATA%\Programs\ZARI (engine started 04:47; old C:\ZARI engine no longer running).
- Renamed Startup\ZARI_Collector.lnk -> ZARI_Collector.lnk.disabled (it started C:\ZARI\ZariBackend.exe); watchdog points at the new engine.
- Ran installed auto_retrain_service.py --no-multiuser --switch-events --model-dir <install>\engine\models: 693 switches,
  top-1 71.2 % / top-3 85.9 %, synced to Documents\ZARI_Data\models. Engine reloaded it at 04:59 (prediction changed, no errors).

## Follow-ups
- Live models were NOT replaced. The installed (old) engine must not get a 30-input forest: do not run
  `auto_retrain_service.py --switch-events` without --no-sync until the new build is installed. After installing the new
  exe, the engine retrains with --switch-events on its schedule (or delete training_status.json to trigger it).
- Switch model knows 8 apps (>= 10 switches each) vs 14 in the snapshot model; rarer apps are not predicted until they have 10 switches.
- The in-app TFLite network stays context-only (12 inputs).
- Not committed or pushed.
