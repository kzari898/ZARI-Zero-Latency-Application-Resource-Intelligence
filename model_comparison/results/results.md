# Model comparison results (2026-12-10T04:09:17)

6,936 snapshots, 14 apps, 2026-08-28 to 2026-12-10. Score = the share of times the app you opened next was among the apps ZARI would preload with your setting (5), using each model the way ZARI would (apps at least 10 % likely, recent days weighted with a 7-day half-life where the model supports it).

## Selected: Random Forest + neural network (ZARI)

Real use (retrained weekly, 4 weeks, 1,387 snapshots): **67.2%**. Without recent-day weighting the same pair scores 65.7%.

## Models that scored below the selected pair

| Model | Real use | Gap |
|---|---|---|
| Average: Random Forest + network + Logistic Regression | 67.0% | -0.1 pts |
| Average: top 5 (RF, LR, Extra Trees, network, XGBoost) | 66.7% | -0.5 pts |
| Average: Random Forest + network | 66.1% | -1.1 pts |
| Extra Trees | 66.1% | -1.1 pts |
| ZARI's neural network alone | 64.7% | -2.5 pts |
| XGBoost | 63.7% | -3.5 pts |
| Neural network (MLP, trained on its own) | 63.2% | -4.0 pts |
| k-Nearest Neighbours | 62.6% | -4.6 pts |
| CatBoost | 61.9% | -5.3 pts |
| SVM (RBF kernel) | 60.8% | -6.4 pts |
| LightGBM | 57.7% | -9.5 pts |
| Gradient Boosting | 54.4% | -12.8 pts |
| Decision Tree | 48.2% | -19.0 pts |
| Naive Bayes | 21.6% | -45.6 pts |

## Models that scored at or above it, and why they were not chosen

**Logistic Regression: 68.7%, +1.5 pts (inside the period-to-period swing of ±10.9 pts).** In the other tests: hold-out (newest 7 days) 89.2% (+1.6 pts), rolling check 79.0% (-1.1 pts). Average rank over all three tests: 4 vs 3.67 for the selected pair. A straight-line model: it cannot learn combinations such as "home Wi-Fi AND evening", which matter more as habits get more varied, and it cannot explain picks beyond one weight per input.

**Average: Random Forest + Logistic Regression: 68.2%, +1.0 pts (inside the period-to-period swing of ±10.9 pts).** In the other tests: hold-out (newest 7 days) 87.6% (+0.0 pts), rolling check 80.1% (-0.0 pts). Average rank over all three tests: 4.33 vs 3.67 for the selected pair. 

**Random Forest alone: 67.2%, +0.0 pts (inside the period-to-period swing of ±10.9 pts).** In the other tests: hold-out (newest 7 days) 86.0% (-1.6 pts), rolling check 80.1% (+0.0 pts). Average rank over all three tests: 4.67 vs 3.67 for the selected pair. It is the core of the selected pair, so choosing the pair keeps everything it does. In these tests the network adds almost nothing on top; its value is live: the engine scores both and switches to the network if the forest starts missing.

**Random Forest + LightGBM (in the network's place): 67.2%, +0.0 pts (inside the period-to-period swing of ±10.9 pts).** In the other tests: hold-out (newest 7 days) 86.0% (-1.6 pts), rolling check 80.1% (+0.0 pts). Average rank over all three tests: 4.67 vs 3.67 for the selected pair. Both halves are tree models, so they tend to miss the same cases; LightGBM here trains on the real labels (the network copies the forest), and the engine would need a C# LightGBM evaluator.


## All three tests (next app among your 5 preloads)

| Model | Hold-out (newest 7 days) | Rolling (5 splits, mean ± swing) | Real use (weekly) | Average rank | Retrain time | Size | Runs in the C# engine |
|---|---|---|---|---|---|---|---|
| Random Forest + neural network (ZARI) | 87.6% | 80.1% ± 10.9% | 67.2% | 3.67 | 35.69 s | 10566 KB | yes (runs today, pure C#) |
| Logistic Regression | 89.2% | 79.0% ± 9.7% | 68.7% | 4 | 0.38 s | 2 KB | easy to add |
| Average: Random Forest + network + Logistic Regression | 89.8% | 79.9% ± 10.8% | 67.0% | 4 | -- s | -- KB | -- |
| Average: Random Forest + Logistic Regression | 87.6% | 80.1% ± 10.5% | 68.2% | 4.33 | -- s | -- KB | -- |
| Random Forest alone | 86.0% | 80.1% ± 10.9% | 67.2% | 4.67 | -- s | -- KB | yes |
| Random Forest + LightGBM (in the network's place) | 86.0% | 80.1% ± 10.9% | 67.2% | 4.67 | -- s | -- KB | needs new C# code for the LightGBM half |
| Average: top 5 (RF, LR, Extra Trees, network, XGBoost) | 89.2% | 79.9% ± 10.8% | 66.7% | 4.67 | -- s | -- KB | -- |
| Extra Trees | 89.2% | 79.8% ± 11.2% | 66.1% | 6 | 0.57 s | 22486 KB | yes (same tree format) |
| Average: Random Forest + network | 89.2% | 79.7% ± 11.2% | 66.1% | 6 | -- s | -- KB | -- |
| ZARI's neural network alone | 87.1% | 77.3% ± 10.4% | 64.7% | 10.33 | -- s | -- KB | yes |
| SVM (RBF kernel) | 89.2% | 75.8% ± 10.0% | 60.8% | 10.33 | 9.14 s | 926 KB | must ship support vectors (your own snapshots) |
| Neural network (MLP, trained on its own) | 81.7% | 77.5% ± 11.5% | 63.2% | 12 | 9.62 s | 55 KB | yes (same layer format) |
| XGBoost | 80.7% | 77.0% ± 9.9% | 63.7% | 12.67 | 3.57 s | 4204 KB | needs new C# code (boosted trees) |
| CatBoost | 79.6% | 77.8% ± 11.3% | 61.9% | 13 | 7.35 s | 2286 KB | needs new C# code (boosted trees) |
| k-Nearest Neighbours | 82.3% | 71.1% ± 9.9% | 62.6% | 13.67 | 0.02 s | 1278 KB | must ship all training rows |
| LightGBM | 67.7% | 73.7% ± 11.2% | 57.7% | 15.67 | 1.74 s | 7436 KB | needs new C# code (boosted trees) |
| Gradient Boosting | 61.3% | 66.8% ± 11.2% | 54.4% | 17 | 6.66 s | 3975 KB | needs new C# code |
| Decision Tree | 52.1% | 65.1% ± 9.2% | 48.2% | 18 | 0.03 s | 109 KB | yes |
| Naive Bayes | 51.1% | 52.1% ± 25.2% | 21.6% | 19 | 0.01 s | 3 KB | easy to add |
| Baseline: most used app at this hour | 83.3% | | | | | | |

## What the Random Forest relies on (feature importance)

- ram usage %: 17.0%
- day of week: 16.0%
- hour: 12.9%
- open app count: 11.6%
- hour (sin): 9.2%
- hour (cos): 7.8%
- battery %: 5.2%
- bluetooth devices: 4.7%
- weekend: 4.1%
- cpu temperature: 3.9%
- wifi signal: 3.2%
- bluetooth on: 2.5%
- charging: 1.8%
- wifi connected: 0.0%
