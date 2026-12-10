---
title: Is there a deep neural network that works best on ZARI's data?
status: done
created: 2026-12-10
updated: 2026-12-10
area: review
---
## Request
"any deep neural network that work best on these data?"

## Actions
Read only: .dev/logs/backend/2026-11-24-previous-app-feature-prototype.md, scripts/auto_retrain_service.py (build_features, prev_app).
Used the 10 Dec comparison results (2026-12-10-lightgbm-xgboost-catboost-comparison).

## Outcome
Answer: no deep tabular network is expected to beat the forest on ~7k rows x 14 numeric inputs (own data: MLP alone ranked 8th,
network alone 6.67 vs pair 2.67; published benchmarks agree trees win at this size). The only deep model with a real chance is a
sequence model (GRU/LSTM over the recent app history), which needs switch-event data ZARI does not collect yet (prev-app test
on 24 Nov gave no gain on snapshot data). Offered to test a deeper MLP / residual MLP in the comparison harness.

## Follow-ups
- To try a sequence model: log every active-app change first (see 2026-11-24 follow-ups).
