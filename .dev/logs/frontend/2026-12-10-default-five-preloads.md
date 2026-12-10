---
title: Default number of preloaded apps = 5; rebuild and push
status: done
created: 2026-12-10
updated: 2026-12-10
area: frontend
---
## Request
"rebuild and push", then mid-turn: "set the preloads number of apps in settings 5 by default".

## Actions
- Default 3 -> 5: AppPrefs.maxPreloadApps default and load fallback (app_prefs_service.dart); `?? 3` fallbacks in
  dashboard_screen, feature_inference_screen (x3), engine_learned_screen, chatbot_response_service (x3);
  engine PreloadSettings.MaxPreloadApps; auto_retrain_service.preload_slots default/fallback.
- Tests updated: profile_and_settings_test (default 5), test_retrain_pipeline (missing file -> 5).
  General User preset stays 3 (SRS spec); a value the user already saved is kept (this PC already had 5).
- .gitignore: catboost_info/ (CatBoost scratch output from model_comparison).
- dotnet test 111 passed, python unittest OK, flutter analyze clean, flutter test 108 passed.
- Rebuilt exe/ZARI-Setup.exe; committed and merged into main, pushed.

## Outcome
See Actions.

## Follow-ups
- Run exe/ZARI-Setup.exe to get user classes, the Engine learned fix and this default on this PC.
