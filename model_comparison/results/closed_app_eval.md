# Closed-app launches: which inputs help (2026-12-10 04:30)

668 real app switches (214 were launches of an app that was not open), 8 apps, 2026-11-10 to 2026-12-10. Scored only on those launches, open apps removed from the guesses. Hold-out: newest 7 days (57 launches). Rolling: 5 time splits (184 launches, row-weighted mean ± swing).

| Inputs | Top-1 hold-out | Top-1 rolling | Top-3 hold-out | Top-3 rolling |
|---|---|---|---|---|
| ZARI today (snapshot-trained forest, context only) | 43.9 % | 42.9 % ± 6.6 | 63.2 % | 71.2 % ± 13.4 |
| Context only (switch-trained) | 52.6 % | 44.6 % ± 9.1 | 77.2 % | 79.3 % ± 7.7 |
| + last app | 50.9 % | 45.7 % ± 5.8 | 75.4 % | 79.9 % ± 7.9 |
| + last 2 apps | 50.9 % | 51.6 % ± 7.7 | 78.9 % | 79.9 % ± 6.6 |
| + last 2 apps + dwell_sec | 50.9 % | 50.5 % ± 7.0 | 77.2 % | 79.9 % ± 6.6 |
| + last 2 apps + open-app flags | 52.6 % | 50.0 % ± 7.7 | 77.2 % | 77.2 % ± 6.9 |
| + last 2 apps + dwell_sec + open flags | 57.9 % | 50.5 % ± 6.5 | 77.2 % | 78.3 % ± 5.6 |
