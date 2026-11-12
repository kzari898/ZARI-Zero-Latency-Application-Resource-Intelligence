---
title: Preload N apps, skip open apps, forest verifier (DNN), real preloading, launch benchmark
status: done
created: 2026-11-12
updated: 2026-11-12
area: backend
---
## Request
Preload exactly the number of apps the user sets; never preload/predict an app that is already open (Edge open -> predict another app); fix the model's app-name strings; add a backup for the random forest that checks whether its predictions are correct; report the deep neural network's status; launches under one second; is there a getlayers.ai plugin.

## Findings (before)
- C# engine ignored the user's preload count (Flutter-only setting in zari_local.db) and preloaded only when top-1 >= 85%.
- Open apps were not excluded in C#: with Edge open 93% of the time, the engine kept predicting Edge.
- Preload launched `<label>.exe` (e.g. "vs code.exe") -> CreateProcess failed; real exe names were never resolved.
- CREATE_SUSPENDED preload: never resumed (ResumePreloadedApp had no caller); Flutter's native version leaked an orphan suspended process + handles on every preload; only the .exe is mapped in a suspended process, so it saved ~nothing.
- Flutter DNN (TFLite): softmax applied twice (max confidence ~21% with 11 apps -> 85% threshold unreachable); bundled model used 20 hard-coded fake labels instead of zari_labels.txt; temperature feature /100 default 25 vs training (t-20)/80 default 45; wifi default -100 vs -80.
- Foreground app = "longest window title", not the real foreground window -> hit/miss scoring noisy.
- Keras training unseeded (73%-85% between runs).

## Actions
- New C#: PreloadPlanner.cs (pure plan: exclude open/blacklisted, renormalise, pinned first, fill N slots, 5% floor, verifier gets last slot on disagreement; PreloadSettings + PreloadSettingsSource reading Documents\ZARI_Data\zari_settings.json), MlpModel.cs (Keras net in C#, parity-checked), ModelHealth.cs (live hit rate per model, last 200 outcomes, model_health.json; switch to network if >=30 outcomes each and >=10 pts better; back when forest catches up; network if forest missing), AppLocator.cs (label -> exe: learned from running windows into app_paths.json, App Paths registry, PATH, install folders), AppWarmer.cs (preload = read exe/DLLs/resources into file cache, background I/O mode, 512 MB budget, low-RAM skip, re-warm after 10 min), LaunchBenchmark.cs (`--bench-launch`, time to first visible window; Store apps via shell:AppsFolder AUMID).
- Edited C#: PredictionEngine.cs (loads forest + network, ScoreForest/ScoreNetwork/ScoreFallback, PredictNextApp excludes open apps), ZARIActionEngine.cs (ExecutePreloads via locator+warmer; removed CREATE_SUSPENDED/resume/cleanup code; toast only >= notify confidence, 30 min per app), Program.cs (loop: settings, both models shadow-scored, primary chosen by ModelHealth, plan N picks; `--check-model` also reports network, Edge-open case, inference time; `--bench-launch`), ContextAwarenessService.cs (GetForegroundWindow).
- Python: mlp_to_dict + zari_mlp.json export/sync; tf seed 42; SYSTEM_APPS += steam client webhelper, steamwebhelper, crashpad_handler, nvcontainer.
- Flutter: tflite_inference.dart (single softmax, labels from asset file, output-size check, features match training), feature_inference_screen.dart (renormalise after removing open apps, N slots, 5% floor, default 3), action_engine_service.dart (toast only >= min confidence or pinned), settings_screen.dart (texts), app_prefs_service.dart (publish zari_settings.json on every change).
- Native: windows/runner/flutter_window.cpp preloadSuspendedProcess -> ResolveExecutable + WarmAppFiles thread (no process started).
- Tests: ZariBackend.Tests PreloadPlannerTests (13), MlpAndHealthTests (8), Fixtures/mlp_fixture.json; scripts/tests/test_mlp_export.py; test/services/tflite_parity_test.dart (8, expected rows from Python build_features).
- Ran: dotnet build -warnaserror (ok), dotnet test 38/38, python unittest 6/6, flutter analyze clean, flutter test 69/69, flutter build windows --release (ok), retrain x2, `--check-model`, `--bench-launch`.
- getlayers.ai: web search found no Claude Code plugin by that name.

## Outcome
- Model (held-out latest 20%, 5.4K rows): forest 84.9% top-1 / 92.2% top-3; network 85.4%; hour baseline 89.8%. Both load in C# with parity OK; 0.11 ms per prediction for both.
- With Edge open the engine now predicts the next app (e.g. android studio 67%, network agrees).
- Warm launch to first window on this PC: Edge 154 ms, VS Code 518 ms, Word 1,057 ms (3,288 ms on the first run before its files were cached), Spotify (Store app) 1,233 ms. Saved to Documents\ZARI_Data\launch_bench.json. Not tested: Android Studio, Teams, WhatsApp, Task Manager (UAC/sign-in prompts, forced close risk).
- Not deployed: the live engine is C:\ZARI\ZariBackend.exe (friends/install.ps1 copy, old code). Not committed.

## Follow-ups
- Deploy: stop ZariBackend, copy ZariBackend\bin\Release\net9.0-windows\win-x64\* to C:\ZARI (or re-run the installer with the new build).
- Open the Flutter app once so it writes zari_settings.json (until then the engine uses defaults: 3 apps).
- Say "push" to commit + merge to main.
- Word/Spotify sit around 1 s; JVM apps (Android Studio) will not be under 1 s from cache warming alone.
- "gun" label is unknown (likely a helper process); check and add to SYSTEM_APPS if so.
- Pinned apps in Flutter still show an invented 95% confidence when the model has no score for them.
