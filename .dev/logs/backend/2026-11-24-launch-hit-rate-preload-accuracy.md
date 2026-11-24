---
title: Live hit rate scored per app launch; Preload Accuracy (top-3) headline
status: done
created: 2026-11-24
updated: 2026-11-24
area: backend
---
## Request
Do #1 (count hits only when the user opens an app: was it predicted/preloaded) and #2 (top-3 as the
headline accuracy).

## Actions
- `git mv` ZariBackend/PredictionOutcomeTracker.cs -> LaunchScorer.cs: PredictionOutcomeTracker replaced by
  LaunchScorer (NewlyOpened / SetPicks / WasReady / Reset); Outcome + AppName kept.
  `git mv` tests -> ZariBackend.Tests/LaunchScorerTests.cs (rewritten, 6 facts + AppName theory);
  ZariBackend.Tests.csproj link updated.
- ModelHealth.cs: per-model SetPicks + OnLaunch (same launch rule) instead of 10-min tracker; window ctor arg
  removed; file gets "Scoring":"launch", old-rule history ignored on load. MlpAndHealthTests updated + 1 new.
- LocalDataManager.cs: removed UpdateOutcomes/GetRecentPending; HitScoringSince() (AppSettings
  hit_scoring_since, created on first call); GetHitRate counts only since then.
- Program.cs: launch scoring after openApps (predictable = model labels + pinned - not installed; skips apps
  ZARI pre-launched itself); one InferenceHistory row per launch (PredictedApp = launched app, 1/0);
  picks = plan.Picks; Reset() when prediction is off / schedule-blocked; per-prediction rows no longer saved.
- HeavyAppPrelauncher.IsPrelaunched + ZARIActionEngine.IsPrelaunchedByZari.
- Flutter: liveHitRateProvider counts only since hit_scoring_since; dashboard tiles "Hit Rate (7d)"
  ("x/y launches were ready") and "Preload Accuracy" (top-3, subtitle first guess + baseline); settings
  "PRELOAD ACCURACY"; ModelInfo.preloadAccuracyLabel; model_metrics_test updated.
- Tests: C# 78/78, flutter analyze clean, model_metrics + profile tests pass, Python 7/7.
- Deployed: backup C:\ZARI\ZariBackend.exe -> .dev/rough/engine-backup-2026-11-24/; dotnet publish; stopped
  engine, copied; watchdog restarted it 21:37:04 (no ZARI_BackgroundCollector task exists on this PC).
  hit_scoring_since = 2026-11-24 21:37:05.

## Outcome
Full flutter test 88/88 pass. windows-release/ZARI-windows.zip rebuilt (73.6 MB) with the new engine + app.
New engine live on this PC; hit rate starts empty and fills as apps are launched. Nothing committed.

## Follow-ups
- Live rate starts empty; needs app launches to fill (no live hit observed yet in this session).
- Apps ZARI pre-launched itself are never scored (conservative).
- Old InferenceHistory rows stay as history (shown in recent list / chatbot).
- Pushed 2026-11-24: 623e38b (windows release) + 282a2c4 (launch scoring), fast-forwarded main fbd0d48..282a2c4, pushed to origin/main.
