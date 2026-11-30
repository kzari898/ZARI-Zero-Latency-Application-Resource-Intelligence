---
title: Threshold vs confidence vs hit rate (inference screen)
status: done
created: 2026-11-29
updated: 2026-11-29
area: review
---
## Request
What is the difference between threshold, confidence and hit rate on the inference screen?

## Actions
Read only: `lib/screens/inference/feature_inference_screen.dart` (confidence dial, `preloadNoiseFloor`, pipeline strip), `lib/services/app_prefs_service.dart` (`LiveHitRate`, `liveHitRateProvider`).

## Outcome
- Confidence: the model's probability for one app on one prediction (dial, ranking %, "x% sure").
- Threshold: the fixed 10% preload floor (`preloadNoiseFloor`, same as C# `PreloadPlanner.NoiseFloor`). Candidates under it are never preloaded. The preload count then caps how many above it get warmed. Not shown as a labelled number on the screen.
- Hit rate: measured after the fact, over 7 days. Hits / (hits + misses) of real app launches scored by the C# LaunchScorer (`InferenceHistory.WasCorrect`). Shown on the Dashboard ("Hit rate · 7d"), not on the inference screen.

## Follow-ups
- None. The threshold could be shown on the screen if the user wants it.
