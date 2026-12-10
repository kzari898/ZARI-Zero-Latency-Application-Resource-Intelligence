---
title: Stacked ensemble (CatBoost, LightGBM, XGBoost, 1D-CNN+BiGRU, LR judge) with app-sequence history
status: done
created: 2026-12-10
updated: 2026-12-10
area: review
---
## Request
Test CatBoost, LightGBM, XGBoost, 1D-CNN + BiGRU and a Logistic Regression meta-learner, all with the "single addition" (app sequence history).

## Actions
- Read scripts/auto_retrain_service.py (load_switch_events, _switches, build_features, recency_weights, split_train_test).
- Counted switch events: 691 (8 apps, 2026-11-10 -> 2026-12-10), prev_app never equals label.
- New model_comparison/stacked_sequence.py: history = previous apps in the same session (assert: first = prev_app);
  trees get last 3 apps one-hot (CatBoost as categorical), GRU reads last 8 apps (embedding -> Conv1D -> BiGRU) + context;
  LR judge by time-ordered blending (bases on first 80 % of train, judge on last 20 %, bases refit on all train).
  Also RF without history, RF + history, average of four, "most common next app after this one". Tests: newest 7 days + 5 rolling splits.
- Scratchpad hist_check.py (not kept): RF with last 1/2/3/5 apps.
- model_comparison/README.md: new section; results/stacked_sequence.md written.

## Outcome
- History: RF top-1 45.2 % -> 69.9 % (newest week), 36.5 % -> 57.2 % (rolling). Last 2 apps best (71.0 % / 60.3 %).
- Best: RF + history ~ CatBoost; stack with LR judge is worse (46.1 % rolling top-1); 1D-CNN+BiGRU below trees (too little data).
- Recommendation: keep the Random Forest, add the last 2 apps (+ time in the current app) as inputs; skip the stack.

## Follow-ups
- To ship: train on switch events (auto_retrain_service --switch-events already supports 1 previous app; extend to 2),
  and the engine must pass the last 2 apps into FeatureVector.cs; parity tests; the in-app TFLite network has 12 inputs only.
- The RF here is trained on 691 switches, not the 6.9k snapshots, so "no history" is not the exact live score.
- Not committed or pushed.
