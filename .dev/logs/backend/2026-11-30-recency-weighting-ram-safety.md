---
title: Recency-weighted retraining + final fit on all rows; RAM safety limit (80%) stops predictions
status: done
created: 2026-11-30
updated: 2026-11-30
area: backend
---
## Request
"Yes add the recent day weighting; we also use neural networks, what about that; in the Safety screen add RAM safety: above 80% it stops predicting; use vector illustrations if needed; don't change the rest."

## Actions
- scripts/auto_retrain_service.py: RECENCY_HALF_LIFE_DAYS = 7 + recency_weights(); RF fit with sample_weight; Keras distillation moved into distil_network() (same weights); new refit_on_all() trains the shipped RF + network on ALL rows after the held-out test and install check (metrics['final_fit'] notes it). Held-out accuracy is still what is reported.
- Engine: ResourceSafetyGuard MaxRamPercent setting (default 80, was a fixed 90 for preloading only), RamOverLimit()/RamRule(); PreloadSettings ram_threshold_pct (80); Program.cs applies it and, at or over the limit, sets "predictions paused: RAM x% >= y%", resets launch scoring and skips the tick (no prediction, no preload, no toast).
- Flutter: SafetySettings.ramThresholdPct (key safety_ram_threshold, 50-95, default 80) + setRamThreshold; resetToDefaults keeps RAM. Published to zari_settings.json. system_monitor: SafetyReason.ram, currentRam/ramThreshold, pure safetyReasonFor() (engine order: temp, battery, RAM); RAM read before the safety check. action_engine_service: zombie/standby cleanup still runs, then pauses at the user's RAM limit (was a fixed 85% with a "Predicted" toast). app_shell: full-screen safety overlay not used for RAM (would lock the app, incl. the screen to change the limit). Dashboard feed + chatbot word RAM blocks correctly.
- Safety screen: verdict/subtitle/status chip/rule check include RAM; new Memory card: vector RAM-module drawing (CustomPainter: board, gold pins with key notch, 8 chips filling with RAM use, red limit line), GB in use, room before the limit, RAM-limit slider + Cautious 70 / Default 80 / Relaxed 90 chips + reset. Thermal, battery and thermal-limit cards unchanged.
- Tests: SettingsAndProbesTests (ram_threshold_pct parse + default 80); new test/safety_rule_test.dart. dotnet test 92 passed; engine build OK; flutter analyze no issues; flutter test 100 passed.
- Dry-run retrain (status to scratchpad, model dir C:\ZARI\models read only): pipeline OK end to end. Install check kept the installed model: candidate 47.9% vs installed 51.2% (2 preloads, 488 rows newer than it); with weighting OFF also kept (49.1% vs 51.1%).
- Release rebuilt (53.9 MB); engine deployed (publish 20:37:53, started 20:38:08), predicting normally (RAM ~50%).
- model_comparison/README.md: notes weighting is now live and its first-guess trade-off.

## Outcome
Done and live. The install check compares a candidate trained only up to the start of its 19-day test window, so after the habit change it keeps the older installed model; the new all-rows model is installed only when that candidate wins.

## Follow-ups
- Done (user chose it): install check now tests on the newest 7 days (TEST_DAYS) - see logs/docs/2026-11-30-model-comparison.md. On 30 Nov the installed model still won the newest week (50.7 % vs 47.7 %), so it stays until a new one does at least as well.
- Not committed/pushed.
