# Model comparison results (2026-11-30T20:52:27)

6,579 snapshots, 12 apps, 2026-08-28 to 2026-11-30. Score = the share of times the app you opened next was among the apps ZARI would preload with your setting (2), using each model the way ZARI would (apps at least 10 % likely, recent days weighted with a 7-day half-life where the model supports it).

## Selected: Random Forest + neural network (ZARI)

Real use (retrained weekly, 3 weeks, 1,316 snapshots): **58.1%**. Without recent-day weighting the same pair scores 57.6%.

## Models that scored below the selected pair

| Model | Real use | Gap |
|---|---|---|
| Extra Trees | 57.7% | -0.4 pts |
| SVM (RBF kernel) | 57.3% | -0.8 pts |
| ZARI's neural network alone | 55.9% | -2.1 pts |
| Gradient Boosting | 51.2% | -6.9 pts |
| Decision Tree | 47.6% | -10.4 pts |
| Naive Bayes | 23.9% | -34.2 pts |

## Models that scored at or above it, and why they were not chosen

**Neural network (MLP, trained on its own): 66.0%, +8.0 pts (inside the period-to-period swing of ±10.1 pts).** In the other tests: hold-out (newest 7 days) 45.7% (-1.4 pts), rolling check 75.1% (-6.5 pts). Average rank over all three tests: 5 vs 3.33 for the selected pair. A network trained on its own cannot say why it picked an app, and ZARI already runs a network next to the forest.

**k-Nearest Neighbours: 59.2%, +1.1 pts (inside the period-to-period swing of ±10.1 pts).** In the other tests: hold-out (newest 7 days) 51.0% (+3.8 pts), rolling check 71.1% (-10.5 pts). Average rank over all three tests: 3.67 vs 3.33 for the selected pair. It must ship every training snapshot to the engine (size and privacy), it cannot give recent days more weight, and each prediction gets slower as data grows.

**Logistic Regression: 58.8%, +0.7 pts (inside the period-to-period swing of ±10.1 pts).** In the other tests: hold-out (newest 7 days) 46.6% (-0.5 pts), rolling check 80.8% (-0.8 pts). Average rank over all three tests: 4.33 vs 3.33 for the selected pair. A straight-line model: it cannot learn combinations such as "home Wi-Fi AND evening", which matter more as habits get more varied, and it cannot explain picks beyond one weight per input.

**Random Forest alone: 58.2%, +0.1 pts (inside the period-to-period swing of ±10.1 pts).** In the other tests: hold-out (newest 7 days) 47.1% (+0.0 pts), rolling check 81.7% (+0.1 pts). Average rank over all three tests: 2.67 vs 3.33 for the selected pair. It is the core of the selected pair, so choosing the pair keeps everything it does. In these tests the network adds almost nothing on top; its value is live: the engine scores both and switches to the network if the forest starts missing.


## All three tests (next app among your 2 preloads)

| Model | Hold-out (newest 7 days) | Rolling (5 splits, mean ± swing) | Real use (weekly) | Average rank | Retrain time | Size | Runs in the C# engine |
|---|---|---|---|---|---|---|---|
| Random Forest alone | 47.1% | 81.7% ± 10.2% | 58.2% | 2.67 | -- s | -- KB | yes |
| Random Forest + neural network (ZARI) | 47.1% | 81.6% ± 10.1% | 58.1% | 3.33 | 24.82 s | 7901 KB | yes (runs today, pure C#) |
| Extra Trees | 47.6% | 81.2% ± 10.2% | 57.7% | 3.67 | 0.41 s | 16399 KB | yes (same tree format) |
| k-Nearest Neighbours | 51.0% | 71.1% ± 8.6% | 59.2% | 3.67 | 0.01 s | 1144 KB | must ship all training rows |
| Logistic Regression | 46.6% | 80.8% ± 8.7% | 58.8% | 4.33 | 0.2 s | 1 KB | easy to add |
| Neural network (MLP, trained on its own) | 45.7% | 75.1% ± 10.2% | 66.0% | 5 | 0.58 s | 50 KB | yes (same layer format) |
| SVM (RBF kernel) | 46.8% | 74.7% ± 8.5% | 57.3% | 6.33 | 4.42 s | 586 KB | must ship support vectors (your own snapshots) |
| ZARI's neural network alone | 46.2% | 77.6% ± 10.1% | 55.9% | 6.67 | -- s | -- KB | yes |
| Gradient Boosting | 43.1% | 67.0% ± 15.9% | 51.2% | 9.33 | 5.15 s | 3128 KB | needs new C# code |
| Decision Tree | 36.6% | 70.0% ± 12.6% | 47.6% | 9.67 | 0.04 s | 85 KB | yes |
| Naive Bayes | 16.6% | 52.2% ± 25.0% | 23.9% | 11 | 0.01 s | 3 KB | easy to add |
| Baseline: most used app at this hour | 45.7% | | | | | | |

## What the Random Forest relies on (feature importance)

- ram usage %: 17.6%
- open app count: 14.7%
- day of week: 14.3%
- hour: 11.3%
- hour (sin): 9.9%
- hour (cos): 7.8%
- bluetooth devices: 5.6%
- weekend: 4.8%
- battery %: 4.3%
- wifi signal: 4.3%
- cpu temperature: 2.9%
- bluetooth on: 1.9%
- charging: 0.5%
- wifi connected: 0.0%
