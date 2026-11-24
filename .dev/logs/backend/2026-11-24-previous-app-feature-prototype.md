---
title: Previous-app feature: prototype + label finding
status: done
created: 2026-11-24
updated: 2026-11-24
area: backend
---
## Request
Add previous-app features to the model and retrain.

## Actions
- Read scripts/auto_retrain_service.py (load/label/features/split), ZariBackend/FeatureVector.cs,
  BackgroundDataCollector.GetTopProcesses, ContextAwarenessService (GetTopForegroundApp, StoreContextData),
  PredictionOutcomeTracker.
- Finding: training label = first non-system app in Process.GetProcesses() order of all windowed apps
  (arbitrary order), NOT the foreground app. Live hit rate scores the real foreground window
  (ContextLogs.ActiveApp). The 75.1% measures "guess the first listed open app", not "next app you use".
- ContextLogs.ActiveApp (real foreground, stored every 30 s + on triggers): 55,101 rows, 2026-10-25..11-24.
- Scratchpad prototype (read-only DB, no repo change): collapse ActiveApp stream into switch events
  (10-min gap = new session), context from nearest ContextSnapshot, chronological 80/20.
  326 switch events (edge 152, spotify 72, vs code 49, powerpoint 30, android studio 23); test 66.
  majority 56.1%, markov 59.1%, RF context-only 53.0% / top-3 81.8%, RF + previous app 62.1% / 86.4%.

- User approved (wants a higher score). Implemented in scripts/auto_retrain_service.py: load_switch_events()
  (ContextLogs -> switch rows, prev_app, dwell_min, context via merge_asof), build_features(df, prev_labels)
  (+one-hot prev app + dwell), prev-app baseline metric, forest JSON prev_app_labels, 4 helper procs added
  to SYSTEM_APPS. Real-data dry run: 353 switches, 8 apps, test 67: RF 46.3% / top-3 74.6%.
- Fair comparison on the same 67 real switches (current app excluded, as the planner does):
  old deployed model 53.7% / 77.6%; new context-only 47.8% / 79.1%; new + previous app 46.3% / 74.6%
  (min 20 switches/app: 54.7/83.0, 52.8/86.8, 49.1/84.9). Previous app gives no gain; differences are
  within noise (SE ~6 pts). Raw ActiveApp stream: only 528 changes in a month (median log gap 10 s),
  user stays in one app for hours.
- Live 9% explained: a prediction is a miss if no switch happens within 10 min; long dwell -> misses.
- `git checkout` revert was denied by the auto-mode classifier, so the new path is opt-in behind
  `--switch-events` (default pipeline unchanged: dry run 73.5%, 0 switch events used). Python tests 7/7 OK.
  No C# change, no model deployed, nothing written to models.

## Outcome
Not deployed: previous app does not raise accuracy on this data. Proposed instead: score live hits per
actual app switch ("was the app you opened already predicted/preloaded").

## Follow-ups
- If approved: train on switch events from ContextLogs, add prev-app one-hot + dwell to
  build_features and FeatureVector.cs (engine tracks last different active app), parity tests, retrain.
- Log every active-app change (not only every 30 s) to collect more switch events.
