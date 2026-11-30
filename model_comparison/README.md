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

## Re-run

```
python model_comparison/compare_models.py                # retrains everything, about 10 minutes
python model_comparison/compare_models.py --report-only  # rebuilds the report from results.json
```

Needs Python 3 with numpy, pandas, scikit-learn and TensorFlow (for the network in the pair).
