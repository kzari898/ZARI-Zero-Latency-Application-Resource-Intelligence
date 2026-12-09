---
title: Prediction mode setting (Smart / Strict) + Minimum chance slider
status: done
created: 2026-12-01
updated: 2026-12-01
area: backend
---
## Request
User idea: a Settings option for the confidence ZARI acts at; a second setting to ignore low chances (e.g. under 10% / 30%); an on/off pair where only one is on: "85% only" mode vs the current mode. "Is this a good idea? Guide me." Then: "do it".

## Actions
- Advice given: one 2-option selector instead of two linked toggles; keep the confidence slider as the bar; add a minimum-chance slider (default 10%) for Smart mode; 30% floor / Strict lower the hit rate; shown % are inflated.
- Engine (ZariBackend/PreloadPlanner.cs): PreloadSettings `prediction_mode` ("smart" default | "strict"), `min_chance` (default 0.10, clamped 0.05-0.50), StrictMode. PreloadPlanner.Floor(settings) = bar in Strict, else min chance; used for model picks and the verifier pick (was the constant NoiseFloor). Pinned apps unchanged. Header comment updated.
- Engine tests (PreloadPlannerTests): parse/clamp of the new keys; Smart min chance 20% drops lower apps; Strict: no picks at 60%, pick at 90%, TopPrediction still shown. dotnet test 101/101; build -warnaserror 0 warnings.
- Flutter lib/services/app_prefs_service.dart: AppPrefs.predictionMode / minChance (+ copyWith, load with clamp, updateSetting, keys prediction_mode / min_chance), getter preloadFloor; published to zari_settings.json.
- lib/screens/settings/settings_screen.dart: "Prediction Mode" SegmentedButton (Smart / Strict) with mode-specific subtitle; slider renamed "Confidence Bar"; "Minimum Chance" slider (5-50%) shown only in Smart mode; heavy-app subtitle mentions the bar.
- lib/screens/inference/feature_inference_screen.dart: in-app fallback uses prefs.preloadFloor instead of the fixed 10%.
- lib/services/chatbot/chatbot_response_service.dart: preload status/rule answers use the real floor and mode (EN / Roman Urdu / Urdu).
- test/services/engine_link_test.dart: new keys published, floor follows the mode.
- flutter analyze: no issues; flutter test 101 passed.
- Release rebuilt (53.9 MB, app.so 18:21); engine deployed (old -> ZariBackend.prev.exe, pid 1156 at 18:22:07, hash = release); predicting (android studio 81.7%, 2 HITs).

## Outcome
Done and live; in windows-release/ZARI-windows.zip.

## Follow-ups
- Not checked visually on screen (Settings row layout with the segmented button).
- Strict mode will warm little at today's scores (55-82%).
- Not committed.
