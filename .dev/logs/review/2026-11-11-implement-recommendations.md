---
title: Implement review recommendations (security deploy, sync, honest ML, hit rate, CI)
status: done
created: 2026-11-11
updated: 2026-11-11
area: review
---
## Request
Do the recommended order from state-check-and-feature-ideas: (1) commit + deploy security fix, (2) fix cloud sync, (3) honest evaluation (item 10) and deploy the real model (item 8), (4) hit-rate dashboard (item 13), (5) CI (item 6). Then report.
Mid-task: user rejected a shell read chain ("cannot be checked against the read block"); switched to Read/Grep/Glob tools for reading and saved that as a feedback memory.

## Actions
Branch `improve/security-ml-reliability` (not merged, not pushed). Commits:
- 694dcfd security fix (see backend/2026-11-11-secure-password-reset.md). Deployed firestore rules + hosting; functions blocked by Spark plan.
- 5358cda cloud sync: Flutter used deleted project zari-f2030 (HTTP 404); now zaripro-a7d6a with ID token via one `_modelUrl` helper. Added database.rules.json (users/$uid owner-only), firebase.json `database`, deployed. C# CloudSyncManager sends token (--token / ZARI_ID_TOKEN), fails clearly without one, no longer uploads over the cloud copy on a failed read; settings under users/{uid}. Verified anonymous read/write = 401.
- 943a3ee ML: auto_retrain_service.py chronological 80/20 split before balancing; metrics top-1/top-3/macro-F1 for RF, hour baseline, legacy centroid, Keras; accuracy = deployed RF; exports zari_forest.json with parity rows; flags --sqlite --model-dir --status-path --no-sync --skip-keras. C#: ForestModel.cs (parity-checked loader), FeatureVector.cs (14 features = build_features), BackgroundDataCollector.CaptureRawContextAsync (live probes; previously battery/RAM/CPU were constants and Wi-Fi always "connected"), PredictionEngine rewrite (forest > centroid > frequency, ReloadIfChanged, removed x1.05 boost), PredictionOutcomeTracker.cs + LocalDataManager.UpdateOutcomes/GetHitRate, `--check-model` CLI. Tests: scripts/tests (5), ZariBackend.Tests xUnit (16) incl. sklearn parity and Python/C# feature parity.
- 6d3bdce RF params: no class balancing, min_samples_leaf=5 (chosen on validation slice of real data).
- 0f3c5c6 Flutter: liveHitRateProvider + Hit Rate (7d) tile; Model Accuracy shows held-out top-1 + top-3 + baseline; removed invented fallbacks (97.1/94.5/94.8%, 517/5.0K rows, fixed date); Time Saved labelled estimate. test/services/model_metrics_test.dart (4).
- 6c04780 .github/workflows/ci.yml (Flutter 3.47.9 analyze+test, dotnet build -warnaserror + test, Python pipeline tests, functions eslint + node --check); functions eslint --fix, JSDoc, max-len 120 ignoring strings.
Commands: flutter analyze (clean), flutter test (37 pass), dotnet build Release -warnaserror (0/0), dotnet test (16 pass), python unittest (5 pass), eslint (0).
Real-data dry run (`--no-multiuser --dry-run --skip-keras`, nothing written): 5,395 rows, 11 apps, chronological split 4,317/1,079.

## Outcome
Real data, held-out latest 20%: legacy centroid (what C# ran) 0-1% top-1; RF with old balancing 57.6%; RF new settings 85.6% top-1 / 92.4% top-3; hour baseline 90.8% (test period is 92% Edge). Validation slice: new 67.6% vs baseline 62.5% vs old 49.4%.
Not done: real retrain/install of the new model (would overwrite live model files and training_status.json); launch-time measurement (ResumePreloadedApp is never called, so preload only warms the disk cache).

## Follow-ups
- User: Blaze plan, then `firebase deploy --only functions`.
- User: run `python scripts/auto_retrain_service.py --no-multiuser` to install the new forest, then `ZariBackend --check-model`.
- User: say "push" to merge the branch into main and push (CI runs on push).
- C# sync from train_model.py needs ZARI_ID_TOKEN; Flutter-side sync works when signed in.
- Data quality: labels like "gun", "steam client webhelper" are helper processes; extend SYSTEM_APPS.
- Next features: launch-time benchmark, sequence features (previous app), README.
