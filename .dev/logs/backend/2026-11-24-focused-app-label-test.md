---
title: Test: focused-app labels vs current snapshot labels
status: done
created: 2026-11-24
updated: 2026-11-24
area: backend
---
## Request
Train on the app actually in focus instead of the first open app, deploy only if better.

## Actions
- Scratchpad experiment only (read-only DB): test = newest 20% of real app switches (65, from 2026-11-18 02:35),
  the app being left excluded (planner never suggests an open app). Training data cut before the test start.
- Old snapshot label equals the focused app in only 59% of snapshots since 2026-10-25.
- Results (first / top-2 / top-3): current deployed 55.4 / 63.1 / 76.9; old labels retrained to the cut
  (5,720 rows) 60.0 / 70.8 / 78.5; focused-app labels (2,324 rows) 49.2 / 63.1 / 72.3; every open app as a
  label (9,625 rows) 49.2 / 66.2 / 80.0. Test is small (SE ~6 pts).

## Outcome
Nothing changed or deployed. Focused labels are worse; the old label works because it learns which apps are
open at a given time, which is what gets launched. A plain retrain with the existing pipeline is the best of
the four.

## Follow-ups
- Retrain now with the normal pipeline (or wait for the weekly retrain ~2026-11-27).
