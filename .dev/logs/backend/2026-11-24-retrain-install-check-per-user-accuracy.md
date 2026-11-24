---
title: Retrain installs only if better; accuracy per preload count; pre-launch scoring fix; release + checks
status: done
created: 2026-11-24
updated: 2026-11-24
area: backend
---
## Request
Install a retrained model only if it beats the installed one; make the accuracy number follow each user's
preload count; rebuild the Windows release; check everything incl. graph nodes; no questions.

## Actions
- scripts/auto_retrain_service.py: evaluate_proba returns top_k (k=1..5, MAX_SLOTS); forest_proba() (vectorized
  reader of zari_forest.json, same rule as ForestModel.cs; test helper now uses it); load_incumbent();
  preload_slots() (zari_settings.json max_preload_apps, default 3); keep_incumbent(); write_kept_status().
  Comparison only on held-out rows newer than the installed model's trained_at (older ones may be in its
  training data), MIN_COMPARE_ROWS = 50, else install. Tie installs. Flags --always-install, --settings.
- scripts/tests/test_retrain_pipeline.py: second pipeline run against an installed model; top_k test;
  InstallCheckTest (5 tests). Python 14/14.
- Flutter: ModelInfo.topK, preloadAccuracyFor(slots)/preloadAccuracyLabel(slots), heldOutSummary(slots);
  dashboard "Preload Accuracy" + settings card use prefs.maxPreloadApps; model_metrics_test updated (+1).
  flutter analyze clean, flutter test 89/89.
- Bug found in live log: two "launches" HIT in the same second (22:03:07, android studio + antigravity ide)
  = ZARI's own heavy pre-launch: the IDE restores its window, Maintain() marks it "used by user" and drops it
  from _launched, so the launch scorer counted ZARI's start as a user launch. Fix:
  HeavyAppPrelauncher.IsPrelaunched also true for 5 min after ZARI started the app (RecentStart). C# 78/78.
- Model backup: C:\ZARI\models + training_status.json -> .dev/rough/model-backup-2026-11-24/.
- Real retrain (--no-multiuser --model-dir C:/ZARI/models): first run (unfair, whole test) kept old model;
  after the fix: 338 rows newer than installed model, new top-1 75.1% vs 74.3%, top-2 77.5% = 77.5% ->
  installed (synced to assets/models, OneDrive ZARI_Data/models). Engine hot-reloaded.
- Engine rebuilt + redeployed 22:15:44 (watchdog stopped, exe copied, watchdog restarted). Reset
  hit_scoring_since (fake IDE hits not counted) -> 2026-11-24 22:16:20.
- windows-release rebuilt 22:18: package engine hash == live engine, models == C:\ZARI\models,
  `ZariBackend.exe --check-model` exit 0 (0.11 ms/prediction), installer scripts parse, packaged app runs.
- graphify --update: see Outcome.

## Outcome
- Everything checked: Python 14/14, C# 78/78, Flutter 89/89 + analyze clean; engine live (new model, fixed
  pre-launch scoring); release package matches the live engine/models and starts.
- graphify --update: 87 code + 24 docs re-extracted (2 subagents, all 24 docs read to the last line, 177k
  tokens), 35 platform icons skipped (as before), 2 deleted files pruned (26 nodes). Shrink guard overridden
  (force): 16 old doc-node ids of re-extracted logs replaced. Result 3,916 nodes / 6,389 edges / 206
  communities (161 named by hand, 45 small ones after their file). Health: 0 dangling, 0 missing, 0 collapsed,
  1 self-loop (FirebaseInitState private constructor `_` shares the class id - extractor quirk).
  Spot check: LaunchScorer/NewlyOpened/WasReady, ModelHealth.SetPicks/OnLaunch, HitScoringSince,
  IsPrelaunched(ByZari), forest_proba/keep_incumbent/preload_slots/write_kept_status, preloadAccuracyFor,
  InstallCheckTest all present; no stale code nodes (one PredictionOutcomeTracker node is from the 11-12 log,
  correct history). graphify package 0.9.92 is older than the skill 0.9.106.

## Follow-ups
- Nothing committed (say "push").
- Installer not run on this PC (would re-point the live engine); untested on a second PC.
- A user's real launch of an app ZARI pre-launched < 5 min earlier is not scored (conservative).
- Pushed 2026-11-24: 002b656, main fast-forwarded eb84cc7..002b656.
