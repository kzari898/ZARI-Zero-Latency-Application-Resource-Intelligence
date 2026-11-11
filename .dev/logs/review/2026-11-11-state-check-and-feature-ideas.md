---
title: State check and feature ideas (strength, power, reliability)
status: done
created: 2026-11-11
updated: 2026-11-11
area: review
---
## Request
Check the project, report how the code is now, and list features that make it stronger, more powerful and more reliable. Do not implement yet.

## Actions
Read only: .dev logs, graphify-out/GRAPH_REPORT.md, README.md, .gitignore, pubspec.yaml, ZariBackend/PredictionEngine.cs, Program.cs, CloudSyncManager.cs, scripts/auto_retrain_service.py, scripts/train_model.py, file sizes.
Ran: `flutter analyze` (no issues), `flutter test` (33/33 pass), `dotnet build ZariBackend` (0 warnings, 0 errors).

## Outcome
- The password-reset security fix is still uncommitted and not deployed (see backend/2026-11-11-secure-password-reset.md).
- CloudSyncManager calls the Realtime Database REST API with no auth token. Either the RTDB rules are open or sync fails silently. Needs checking in the console.
- friends/ tracks a 78 MB ZariBackend.exe, a .pdb and a 33 MB package.zip in git.
- .gitignore has a blanket `*.json` rule.
- ML: the deployed C# engine uses centroid cosine similarity, not the RF; random train_test_split on time-series data; no sequence features.
- 75 catch blocks in C# and 32 empty catches in lib/ hide failures. No C# tests, no CI, README is boilerplate.
- Gave a prioritised feature list (reliability, ML power, product features).

## Follow-ups
Recommended order implemented: see review/2026-11-11-implement-recommendations.md.
