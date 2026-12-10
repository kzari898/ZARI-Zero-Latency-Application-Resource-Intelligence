---
title: LightGBM / XGBoost / CatBoost vs ZARI's RF + network (and LightGBM in the network's place)
status: done
created: 2026-12-10
updated: 2026-12-10
area: review
---
## Request
"what if we use lgbm instead of neural network MLP?" then "do it also give suggestion which [model] to be used which is more accurate".

## Actions
- pip install lightgbm 4.7.0, xgboost 3.4.1, catboost 1.2.10 (user's global Python).
- model_comparison/compare_models.py: added LightGBM, XGBoost (IntLabels wrapper: needs 0..n-1 labels), CatBoost to OTHERS;
  new pair "Random Forest + LightGBM (in the network's place)" using picks_pair with LightGBM probs; ENGINE_FIT / WHY_NOT entries.
- Old results copied to scratchpad (results_30nov) before the run; ran the script: results/ (json, md, html) regenerated.
- model_comparison/README.md: new "Update 10 Dec 2026" section (table + verdict); 30 Nov section left as is.

## Outcome
6,927 rows, 14 apps, 5 preloads (user's setting). Average rank: Logistic Regression 2.33, RF + network (ZARI) 2.67,
RF + LightGBM 3.00, RF alone 3.33, Extra Trees 3.33 ... XGBoost 8.33, CatBoost 9.00, LightGBM 11.67.
- RF + LightGBM = RF alone in rolling (80.1 %) and weekly (66.9 %); hold-out 85.3 % vs 87.0 % with the network. No gain.
- LightGBM alone: 66.7 / 73.4 / 58.1 % (weakest booster). Best booster XGBoost, still below RF in every test.
- Logistic Regression's lead is inside noise (hold-out test only 177 rows; ±10 pt swing). Recommendation: keep RF + network.

### Combinations (user: "what about combination of different models?")
- compare_models.py: four soft-voting mixes added in evaluate_block (average probabilities): RF + LR, RF + network,
  RF + network + LR, top 5 (RF, LR, Extra Trees, network, XGBoost). Re-ran; results/ regenerated; README subsection added.
- Average rank of 19: ZARI pair 3.67 (1st), LR 4.00, RF+network+LR 4.00, RF+LR 4.33, top 5 4.67, RF+network avg 6.00.
- RF + LR is never worse than the pair (+1.0 pt weekly), inside the ±10 pt swing. Recommendation unchanged: keep the pair.
- Stacking (meta-model on out-of-fold probabilities) not tested.

## Follow-ups
- Hold-out week has only 177 rows (little data collected in the last 7 days), so that test is weak.
- Not committed or pushed.
