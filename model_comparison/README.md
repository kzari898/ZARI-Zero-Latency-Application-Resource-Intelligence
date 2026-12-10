# Model comparison: why ZARI uses a Random Forest with a neural network

ZARI predicts which app you will open next and preloads the top few. It runs a **Random Forest**
with a **neural network as its second opinion**: the network learns by copying the forest, and when
its top app differs, it takes the forest's last preload slot. The engine also scores both live and
switches to the network if the forest starts missing.

This folder tests that pair against eight standard models on **real ZARI data**.

- `compare_models.py`: the experiment (re-run it any time; it reads your own data).
- `results/report.html`: open in a browser: bar charts, the models above and below the pair, and every number.
- `results/results.md`, `results/results.json`: the same results as tables / raw numbers.

Numbers below: run of **30 Nov 2026**, 6,579 snapshots, 12 apps, 28 Aug to 30 Nov 2026, 2 preloaded apps.

## How the test was made fair

Every model is used the way ZARI would use it:

- the same data, cleaning, labels and 14 context features as the real retraining
  (`scripts/auto_retrain_service.py` is imported, not copied);
- the same preload rule: the top apps that are at least 10 % likely;
- the same recent-day weights (a 7-day-old snapshot counts half) for every model that supports
  them; k-Nearest Neighbours cannot use weights;
- the pair is trained by the real training code, network included.

Score = the share of times the app you really opened next was among the apps ZARI would preload.
Three tests, all training on the past and testing on the future (never a random split: snapshots
minutes apart are near-copies and would inflate every score):

1. **Hold-out:** the newest 7 days, exactly like the real retraining's install check.
2. **Rolling check:** 5 time periods, so one lucky period cannot decide.
3. **Real use:** retrained once a week like the engine, predicting the following week (3 weeks).

## Results (next app among your 2 preloads)

| Model | Newest 7 days | Rolling (mean ± swing) | Weekly real use | Average rank |
|---|---|---|---|---|
| Random Forest alone | 47.1 % | **81.7 %** ± 10.2 | 58.2 % | **2.67** |
| **Random Forest + neural network (ZARI)** | 47.1 % | 81.6 % ± 10.1 | 58.1 % | **3.33** |
| Extra Trees | 47.6 % | 81.2 % ± 10.2 | 57.7 % | 3.67 |
| k-Nearest Neighbours | **51.0 %** | 71.1 % ± 8.6 | 59.2 % | 3.67 |
| Logistic Regression | 46.6 % | 80.8 % ± 8.7 | 58.8 % | 4.33 |
| Neural network trained on its own | 45.7 % | 75.1 % ± 10.2 | **66.0 %** | 5.00 |
| SVM (RBF kernel) | 46.8 % | 74.7 % ± 8.5 | 57.3 % | 6.33 |
| ZARI's neural network alone | 46.2 % | 77.6 % ± 10.1 | 55.9 % | 6.67 |
| Gradient Boosting | 43.1 % | 67.0 % ± 15.9 | 51.2 % | 9.33 |
| Decision Tree | 36.6 % | 70.0 % ± 12.6 | 47.6 % | 9.67 |
| Naive Bayes | 16.6 % | 52.2 % ± 25.0 | 23.9 % | 11.00 |
| Baseline: most used app at this hour | 45.7 % | | | |

## Verdict

**The Random Forest family is the most consistent choice.** Ranked across all three tests, the
forest alone (2.67) and the ZARI pair (3.33) come first. Every other model wins at most one test
and drops clearly in another.

**Scored below the pair in real use:** Extra Trees, SVM, ZARI's network alone, Gradient Boosting,
Decision Tree, Naive Bayes.

**Scored at or above the pair in real use, and why they were not chosen:**

- **Neural network trained on its own: 66.0 % (+8.0 pts).** This is the biggest lead, but over only
  3 weeks of data, and it is the same model that falls 6.5 points behind in the rolling check
  (75.1 %) and 1.4 points behind on the newest 7 days. It wins one test and loses two. It also
  cannot say why it picked an app, and ZARI already runs a network next to the forest.
- **k-Nearest Neighbours: 59.2 % (+1.1 pts).** Best on the newest 7 days, but 10.5 points behind
  in the rolling check. It must ship every training snapshot to the engine (size and privacy),
  cannot weight recent days, and gets slower as data grows.
- **Logistic Regression: 58.8 % (+0.7 pts).** Slightly behind in the other two tests. It is a
  straight-line model, so it cannot learn combinations like "home Wi-Fi AND evening".
- **Random Forest alone: 58.2 % (+0.1 pts).** It is the core of the pair, so the pair keeps
  everything it does. Honestly, in these tests the network adds almost nothing on top. Its value
  is live: it is the second opinion and the backup the engine switches to if the forest misses.

All these gaps are inside the ±10-point swing between periods, so none of them is proof that one
model is better. The pair is chosen because it is in the top group in every test, runs in the C#
engine today with no Python or TensorFlow on the user's PC, can explain its picks (below), and
learns your recent days.

**Clearly worse and ruled out:** Gradient Boosting, Decision Tree, Naive Bayes.

## What the Random Forest relies on

RAM usage 17.6 %, open-app count 14.7 %, day of week 14.3 %, time of day (three hour features)
29.0 %, Bluetooth devices 5.6 %, weekend 4.8 %, battery 4.3 %, Wi-Fi signal 4.3 %, the rest under 3 % each.

## Why scores on the newest data are lower than the rolling check

Your habits changed in November. In the training months Edge was 81 % of the labels and VS Code
0.9 %; from 11 to 30 Nov, Edge was 57 %, VS Code 21 %, Spotify 17 %. Every model is worse on new
habits until it has seen enough of them. On the newest 7 days even "most used app at this hour"
(45.7 %) is close to the models.

## How to get higher accuracy (measured)

1. **Recent-day weighting** (a 7-day-old snapshot counts half). In the earlier daily-retrain run it
   raised the forest from 60.9 % to 65.1 %; in this weekly run the pair goes from 57.6 % to 58.1 %.
   It costs some first-guess accuracy, so it pays off for 2 or more preloads. **Now used by the real
   retraining** (`RECENCY_HALF_LIFE_DAYS`), which also trains the shipped model on all rows after the test.
2. **Preloading 3 apps instead of 2 barely helps** (+0.5 to +1.6 points for the pair): the third
   most likely app is usually under 10 % likely, so ZARI's preload rule skips it anyway. (An earlier
   estimate of +8 points ignored that rule.)
3. **The install check now tests on the newest 7 days** (`TEST_DAYS`), so a new model is judged
   after it has learnt your recent habits. It still installs a new model only if it does at least
   as well as the installed one; on 30 Nov the installed model was still better on the newest week
   (50.7 % vs 47.7 %), so it was kept.
4. **More data per day:** recent days have only 40 to 230 snapshots (the PC is on a few hours).
5. **Better labels:** the label is "the first app in a snapshot", not the app you actually switched
   to. Training on real app switches (the experimental `--switch-events` mode) should be a better
   signal once enough switches are logged.

## Limits of this test

- One person's data and 12 apps; another user can get different numbers.
- The weekly test covers 3 weeks; the rolling check covers more periods but older data.
- Competitors use sensible defaults, not heavy tuning; tuning could move them a few points,
  still inside the swing above.

## Update 10 Dec 2026: LightGBM, XGBoost and CatBoost added

Re-run on 6,927 snapshots, 14 apps, at the current setting of **5 preloads** (so the scores are higher than the
30 Nov table above, which used 2; compare rows within one table only). `results/` now holds this run.
New: LightGBM, XGBoost, CatBoost, and **Random Forest + LightGBM**, where LightGBM takes the neural network's
place as the second opinion (same rule: it takes the last slot when its top app differs).

| Model | Newest 7 days | Rolling (mean ± swing) | Weekly real use | Average rank |
|---|---|---|---|---|
| Logistic Regression | 88.7 % | 79.1 % ± 9.6 | **68.6 %** | **2.33** |
| **Random Forest + neural network (ZARI)** | 87.0 % | **80.1 %** ± 10.8 | 66.9 % | 2.67 |
| Random Forest + LightGBM | 85.3 % | **80.1 %** ± 10.7 | 66.9 % | 3.00 |
| Random Forest alone | 85.3 % | **80.1 %** ± 10.8 | 66.9 % | 3.33 |
| Extra Trees | 88.7 % | 79.9 % ± 11.0 | 66.1 % | 3.33 |
| ZARI's neural network alone | 86.4 % | 76.7 % ± 11.4 | 64.8 % | 6.67 |
| XGBoost | 80.2 % | 76.9 % ± 9.8 | 63.7 % | 8.33 |
| CatBoost | 78.5 % | 77.7 % ± 11.3 | 61.7 % | 9.00 |
| LightGBM | 66.7 % | 73.4 % ± 10.6 | 58.1 % | 11.67 |

**LightGBM in place of the network: no.** As the second opinion it changes nothing in the rolling and weekly tests
(the same 80.1 % and 66.9 % as the forest alone) and scores 1.7 points lower than the network on the newest week.
Both are tree models, so LightGBM misses the same cases as the forest. On its own it is the weakest of the three
boosters (8.8 points below the forest in real use) and would need new C# and Dart code.

**Best booster: XGBoost**, then CatBoost, then LightGBM. All three stay below the Random Forest in every test.
CatBoost brings no advantage here: all 14 inputs are numbers, not categories.

**Most accurate overall: no model is clearly better than ZARI's pair.** Logistic Regression ranks first on average,
but by small margins: +1.7 points on the newest week (177 test rows, about 3 predictions), +1.7 in weekly use and
-1.0 in the rolling check. Every gap is far inside the ±10-point swing between periods. **Keep the Random Forest +
neural network.**

### Combinations (soft voting, same day)

Each mix averages the models' probabilities, then uses the normal preload rule. Re-run a few hours later with
slightly more data, so the single models moved by under 1 point; the full table is in `results/`.

| Model | Newest 7 days | Rolling (mean ± swing) | Weekly real use | Average rank (of 19) |
|---|---|---|---|---|
| **Random Forest + network (ZARI, slot rule)** | 87.6 % | **80.1 %** ± 10.9 | 67.2 % | **3.67** |
| Logistic Regression alone | 89.2 % | 79.0 % ± 9.7 | **68.7 %** | 4.00 |
| Average: RF + network + Logistic Regression | **89.8 %** | 79.9 % ± 10.8 | 67.0 % | 4.00 |
| Average: RF + Logistic Regression | 87.6 % | **80.1 %** ± 10.5 | 68.2 % | 4.33 |
| Average: top 5 (RF, LR, Extra Trees, network, XGBoost) | 89.2 % | 79.9 % ± 10.8 | 66.7 % | 4.67 |
| Average: RF + network | 89.2 % | 79.7 % ± 11.2 | 66.1 % | 6.00 |

**No combination is clearly better.** With them in the race, ZARI's pair ranks first on average. The only mix that
is never worse than the pair is **RF + Logistic Regression** (same on the newest week and rolling, +1.0 point
weekly), and that gain is far inside the ±10-point swing. Adding more models (top 5) does not help: they mostly
agree, so averaging them changes little. Keep the pair; RF + Logistic Regression is the one mix worth re-testing
once there is more data (Logistic Regression is a 2 KB model and easy to add to the C# engine).

## Update 10 Dec 2026: stacked ensemble with app-sequence history

`stacked_sequence.py` (results in `results/stacked_sequence.md`). Every model gets the **app history**: the apps
used before each switch in the same session. Data = **691 real app switches** (8 apps, 67 sessions, 10 Nov to
10 Dec), not snapshots: in snapshots the previous row is nearly always the same app, which would leak the answer.

| Model | Top-1 newest 7 days | Top-1 rolling | Top-3 newest 7 days | Top-3 rolling |
|---|---|---|---|---|
| **Random Forest + history** | **69.9 %** | 57.2 % ± 7.3 | **86.0 %** | **82.3 %** ± 4.8 |
| CatBoost (history as app names) | 69.4 % | **58.6 %** ± 7.7 | 84.4 % | 81.9 % ± 5.6 |
| XGBoost | 67.2 % | 54.4 % ± 6.9 | 82.3 % | 81.7 % ± 2.5 |
| Average of the four | 67.2 % | 53.2 % ± 8.3 | 83.3 % | 79.8 % ± 4.5 |
| LightGBM | 65.1 % | 49.9 % ± 7.6 | 80.6 % | 81.2 % ± 2.9 |
| Most common next app after this one | 61.8 % | 49.4 % ± 11.4 | 79.0 % | 81.9 % ± 6.5 |
| 1D-CNN + BiGRU | 64.5 % | 53.0 % ± 9.3 | 80.6 % | 75.1 % ± 5.2 |
| Stack: four + Logistic Regression judge | 66.7 % | 46.1 % ± 10.4 | 80.1 % | 72.7 % ± 2.0 |
| Random Forest, no history (ZARI's inputs today) | 45.2 % | 36.5 % ± 4.6 | 78.5 % | 73.9 % ± 4.2 |

**The history is the win, not the model mix.** The same forest goes from 45.2 % to 69.9 % top-1 on the newest week
(+24.7 points; +20.7 in the rolling check, twice the swing). **The stack is worse than its own parts:** the judge
learns from only the last 20 % of each training period (23 to 100 switches), too few to learn whom to trust.
The 1D-CNN + BiGRU is below the tree models: 691 rows is far too little for a sequence network.

How much history (Random Forest, top-1 newest 7 days / rolling): last 1 app 63.4 % / 48.5 %, **last 2 apps
71.0 % / 60.3 %**, last 3 69.9 % / 57.2 %, last 5 68.3 % / 57.7 %. Two apps is enough.

Caveat: the forest here trains on the 691 switches only, not ZARI's ~6,900 snapshots, so "no history" is not the
live model's exact score; the gap between the two forests on the same rows is what this test measures.

## Update 10 Dec 2026: closed-app launches, dwell time and open apps (shipped: last 2 apps)

`closed_app_eval.py` (results in `results/closed_app_eval.md`). ZARI never preloads an app that is already open,
so this scores only **launches of an app that was not open** (214 of 668 switches), with open apps removed from
the guesses. "Open" = the running apps in the engine's log row just before the switch.

| Inputs (Random Forest) | Top-1 newest 7 days | Top-1 rolling | Top-3 newest 7 days | Top-3 rolling |
|---|---|---|---|---|
| ZARI before (snapshot-trained, context only) | 43.9 % | 42.9 % ± 6.6 | 63.2 % | 71.2 % ± 13.4 |
| Switch-trained, context only | 52.6 % | 44.6 % ± 9.1 | 77.2 % | 79.3 % ± 7.7 |
| + last app | 50.9 % | 45.7 % ± 5.8 | 75.4 % | 79.9 % ± 7.9 |
| **+ last 2 apps (shipped)** | 50.9 % | **51.6 %** ± 7.7 | **78.9 %** | **79.9 %** ± 6.6 |
| + last 2 apps + dwell_sec | 50.9 % | 50.5 % ± 7.0 | 77.2 % | 79.9 % ± 6.6 |
| + last 2 apps + open-app flags | 52.6 % | 50.0 % ± 7.7 | 77.2 % | 77.2 % ± 6.9 |
| + last 2 apps + dwell_sec + open flags | **57.9 %** | 50.5 % ± 6.5 | 77.2 % | 78.3 % ± 5.6 |

- **Most of the gain is training on real switches** instead of snapshots: top-3 +14 points on the newest week, +8 rolling.
- The large history gain seen on all switches (45 -> 70 % top-1) came mostly from moving between apps that were
  already open. On closed-app launches the last 2 apps add about +7 points top-1 in the rolling check.
- **dwell_sec and open-app flags: no measurable gain**, so they are not shipped (the loader still records them
  for re-tests). Their best row (57.9 %) is 3 launches out of 57 above the shipped one and lower in the rolling check.

Shipped: `auto_retrain_service.py --switch-events` (the engine passes it) trains on switches with the last 2 apps;
`ZariBackend/SwitchHistory.cs` + `FeatureVector.BuildWithHistory` build the same inputs live.

## Re-run

```
python model_comparison/compare_models.py                # retrains everything, about 10 minutes
python model_comparison/compare_models.py --report-only  # rebuilds the report from results.json
```

Needs Python 3 with numpy, pandas, scikit-learn and TensorFlow (for the network in the pair).
