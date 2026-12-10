# Stacked ensemble with app-sequence history (2026-12-10 04:21)

691 real app switches, 8 apps (android studio, chrome, edge, microsoft teams, powerpoint, spotify, vs code, word), 67 sessions, 2026-11-10 to 2026-12-10. Next app = the app switched to. Hold-out: newest 7 days (186 switches). Rolling: 5 time splits (mean ± swing).

| Model | Top-1 hold-out | Top-1 rolling | Top-3 hold-out | Top-3 rolling | Top-5 hold-out | Top-5 rolling |
|---|---|---|---|---|---|---|
| Random Forest + history | 69.9 % | 57.2 % ± 7.3 | 86.0 % | 82.3 % ± 4.8 | 91.9 % | 90.6 % ± 4.1 |
| CatBoost | 69.4 % | 58.6 % ± 7.7 | 84.4 % | 81.9 % ± 5.6 | 89.8 % | 90.8 % ± 2.3 |
| XGBoost | 67.2 % | 54.4 % ± 6.9 | 82.3 % | 81.7 % ± 2.5 | 88.7 % | 92.7 % ± 2.4 |
| Average of the four | 67.2 % | 53.2 % ± 8.3 | 83.3 % | 79.8 % ± 4.5 | 89.2 % | 90.8 % ± 3.2 |
| LightGBM | 65.1 % | 49.9 % ± 7.6 | 80.6 % | 81.2 % ± 2.9 | 87.6 % | 90.6 % ± 2.7 |
| Most common next app after this one | 61.8 % | 49.4 % ± 11.4 | 79.0 % | 81.9 % ± 6.5 | 87.6 % | 90.8 % ± 4.4 |
| 1D-CNN + BiGRU | 64.5 % | 53.0 % ± 9.3 | 80.6 % | 75.1 % ± 5.2 | 84.9 % | 88.2 % ± 5.5 |
| Stack: four models + Logistic Regression judge | 66.7 % | 46.1 % ± 10.4 | 80.1 % | 72.7 % ± 2.0 | 88.2 % | 85.0 % ± 6.0 |
| Random Forest (ZARI today, no history) | 45.2 % | 36.5 % ± 4.6 | 78.5 % | 73.9 % ± 4.2 | 85.5 % | 88.7 % ± 4.3 |
