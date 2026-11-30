---
title: Model comparison folder (RF + NN vs others) + how to raise accuracy
status: done
created: 2026-11-30
updated: 2026-11-30
area: docs
---
## Request
1) Explain "train on 100 % after testing"; what is needed for high accuracy; create a "model comparison" folder showing Random Forest is the better choice.
2) Follow-up: do the recommendation (install check on newest 7 days); compare "Random Forest + neural network" with the others, keep mostly those below it, and for any above give the reason it was not chosen.

## Actions
- Round 1: model_comparison/compare_models.py (9 models, hold-out 80/20, TimeSeriesSplit(5), daily walk-forward incl. RF recency variants) + README. Found the habit shift (Edge 81% -> 57%, VS Code 0.9% -> 21%). Corrected my claim that refitting on 100 % alone helps (it did not; recency weighting did).
- scripts/auto_retrain_service.py: TEST_DAYS = 7 / MIN_TEST_ROWS = 100; split_train_test holds out the newest 7 days (falls back to newest 20 % when the window has < 100 rows or > half the data); logs the test window. New scripts/test_retrain_split.py (plain asserts) passes.
- Dry runs (status to scratchpad): 7-day window, weighted: candidate 47.7 % vs installed 50.7 % (2 preloads, 493 rows newer than it) -> kept; unweighted 47.1 % vs 50.7 % -> kept. The older model was genuinely better on the newest week.
- Rewrote compare_models.py: adds "Random Forest + neural network (ZARI)" (weighted RF + zari.distil_network, scored with PreloadPlanner's verifier rule), "Random Forest alone", "ZARI's neural network alone"; every model scored with ZARI's preload rule (10 % floor) and the same recency weights where supported (k-NN cannot); tests: newest 7 days (production split), rolling 5, weekly retrain like the engine (3 weeks) + pair without weighting; average rank across tests; report groups models below / at-or-above the pair with data-backed "why not chosen" (their scores in the other two tests + average rank) and design reasons; --report-only rebuilds from results.json.
- Ran it (~10 min). Checked every reason text against the data and fixed false ones (MLP "swings more", SVM "slowest", GB "least stable"). Verified the README "+8 pts for 3 preloads" claim: false under the 10 % rule (+0.5..+1.6) -> corrected.
- README rewritten with the new results and honest verdict. Removed __pycache__ folders.

## Outcome
Average rank over 3 tests: RF alone 2.67, RF + NN (ZARI) 3.33, Extra Trees 3.67, k-NN 3.67, LR 4.33, MLP alone 5.0. Above the pair in weekly real use: MLP alone 66.0 % (+8.0, but -6.5 rolling, -1.4 hold-out), k-NN 59.2 %, LR 58.8 %, RF alone 58.2 %; all within the ±10 pt swing. Below: Extra Trees, SVM, ZARI NN alone, GB, DT, NB. All models kept in the report (none hidden).

- Release: first only the training script was copied in and re-zipped (app was open); after the user closed it, full rebuild: windows-release/ZARI-windows.zip 53.9 MB (20:56), app\data\app.so present, TEST_DAYS = 7, RECENCY_HALF_LIFE_DAYS = 7, installer task fix present.

## Follow-ups
- Not committed/pushed.
