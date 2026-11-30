---
title: Why the assistant says 89% accuracy but Settings shows 74%
status: done
created: 2026-11-29
updated: 2026-11-29
area: review
---
## Request
"i asked the assistant he said that the model accuracy is 89% but in settings it shows 74% why?"

## Actions
Read (no edits): lib/services/chatbot/chatbot_response_service.dart (_handleModelStatus), lib/services/sqlite_service.dart (getPredictionSummary), lib/screens/settings/settings_screen.dart (_ModelInfoCard), lib/services/app_prefs_service.dart (ModelInfo.preloadAccuracyFor).

## Outcome
Two different measurements, both labelled "accuracy":
- Settings "Preload accuracy" = the trained model's score on held-out test data, at the user's preload count (topK[slots-1] from the training result). Fixed until the next retrain.
- Assistant "Accuracy" = live hit rate from the app's own inference_history table: rows marked correct / rows scored. Only covers the in-app predictions that got scored, so the sample can be small and skewed.
Also found: assistant replies still say preloading needs an "85% threshold" (chatbot_response_service.dart lines ~374 and ~565); the real rule is top-N above 5%.
Actual DB values not read (data folder is outside the project).

## Follow-ups
- Offered: label both numbers in the assistant (test accuracy + live hit rate with sample size) and fix the 85% text.
