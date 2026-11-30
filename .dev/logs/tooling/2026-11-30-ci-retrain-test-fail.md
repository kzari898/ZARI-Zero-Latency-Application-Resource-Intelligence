---
title: CI fail - retrain pipeline test after refit-on-all change
status: done
created: 2026-11-30
updated: 2026-11-30
area: tooling
---
## Request
User got a GitHub CI failure email: "Retrain pipeline tests (synthetic data)" failed; other jobs passed.

## Actions
- Ran `python -m unittest discover -s scripts/tests` locally: reproduced 1 failure in
  `test_second_run_is_compared_with_the_installed_model` (installed top_k 0.82 vs new 0.72).
- Cause: commit 3fd88eb made the shipped model refit on all rows (`refit_on_all`), so the
  installed model in the test has seen the test rows; the test still assumed a tie.
- Edited `scripts/tests/test_retrain_pipeline.py`: removed the stale equality assert, updated comment.
  Tie -> install rule stays covered by `test_uses_the_users_preload_count`.
- Re-ran: 14 tests OK.
- User asked to make the comparison fair too: run 1 now trains on only the first
  `DAYS - TEST_DAYS - 1` days (13 of 21) and its trained_at is set to the end of that data, so the
  newest TEST_DAYS (the test set) are rows it never saw. The test now asserts the install check
  picked the better model on those rows (kept vs installed, at 2 preloads).
- Re-ran: 14 tests OK.

## Outcome
Test fixed and fair; pushed to main (48c5589).

## Follow-ups
- Confirm the next CI run is green.
- Pushed: commit 48c5589 on ui-motion, fast-forwarded main, pushed main to origin
  (PowerShell push had no credential prompt; pushed from Git Bash).
