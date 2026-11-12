---
title: Check CI, install retrained model, install plugins
status: done
created: 2026-11-12
updated: 2026-11-12
area: tooling
---
## Request
Do items 1, 2 and 5 from the status check: check the first CI run, install the new forest model, install the agent-skills and ponytail plugins.

## Actions
1. CI: repo is private; queried the GitHub Actions API with the stored git credential (token not printed or saved). Run 43090910843 on 3c91365 failed. Only "Flutter analyze + test" failed: `flutter analyze` warned that assets/lottie/, assets/images/, assets/fonts/ don't exist (they are empty locally and git doesn't track empty folders). The C# build+tests, Python pipeline tests and functions lint jobs passed. Earlier run on 0dfb091 was cancelled (superseded).
   - Fix: removed the three unused folders from `pubspec.yaml` (nothing in lib/ references them). Local `flutter analyze`: no issues.
2. Model: backed up the old Release models dir + training_status.json to `.dev/rough/model-backup-2026-11-12/`. Ran `python scripts/auto_retrain_service.py --no-multiuser`: 5,408 rows, 11 classes, chronological split 4,326/1,082. RF top-1 85.2% / top-3 91.9% / macro-F1 0.13; hour baseline 90.3%; legacy centroid 0.0%; Keras/TFLite 81.9%. Wrote zari_forest.json (200 trees), tflite, labels, weights to the Release models dir and synced them to assets/models, OneDrive ZARI_Data/models and C:\ZARI\models; updated training_status.json.
   - `ZariBackend.exe --check-model`: forest loaded (200 trees, 11 apps), active model Forest, sample prediction OK, exit 0.
5. Plugins: `claude plugin marketplace add addyosmani/agent-skills` and `DietrichGebert/ponytail`, then installed `agent-skills@addy-agent-skills` (0.6.15) and `ponytail@ponytail` (5.3.3), user scope, both enabled. ponytail has 4 unset userConfig options.

## Outcome
CI failure found and fixed locally, not yet committed or pushed. New model is live and verified by the backend. Both plugins installed.

## Follow-ups
- Say "push" to commit pubspec.yaml + new assets/models files and re-run CI.
- The old copies in OneDrive ZARI_Data/models and C:\ZARI\models were overwritten without a separate backup (Release dir backup + git history of assets/models cover the same files).
- Model still loses to the hour baseline on the test slice (93% Edge); per-class recall for spotify / vs code is 0. Needs more varied data or sequence features.
- Run `/plugin configure ponytail@ponytail` to set its 4 options; restart Claude Code to load the plugins.
- linux/macos/windows generated plugin registrants show as modified (line endings only, no content diff).
