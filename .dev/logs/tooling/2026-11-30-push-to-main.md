---
title: Push 30 Nov work to main
status: done
created: 2026-11-30
updated: 2026-11-30
area: tooling
---
## Request
"push" (standing rule: commit, merge into main, push main).

## Actions
- git add -A (64 files); secret scan of added lines: 3 hits, all the word "password" in UI text / logs (false positives). windows-release/, build/, *.env stay ignored.
- First commit attempt via a PowerShell here-string failed (message passed as pathspecs); nothing committed. Committed from a message file: 3fd88eb.
- Push from PowerShell failed ("could not read Username ... terminal prompts disabled"); from the Bash shell the credential manager worked: main fast-forwarded b2353e8..3fd88eb and pushed; ui-motion pushed too.

## Outcome
origin/main = 3fd88eb (installer fix, train-now errors, heavy-app close, notification fixes, RAM safety, recency-weighted retraining + 7-day install check, model_comparison, chatbot honesty, earlier UI redesign, .dev logs).

## Follow-ups
- For future pushes use the Bash shell (PowerShell git cannot reach the GitHub credential prompt here).
