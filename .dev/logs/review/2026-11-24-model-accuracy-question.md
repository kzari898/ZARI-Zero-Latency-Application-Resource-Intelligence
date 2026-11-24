---
title: Model accuracy questions (75%, live hit rate, other users)
status: done
created: 2026-11-24
updated: 2026-11-24
area: review
---
## Request
Is the model working, how accurate is it, why 75% and not 88%+, does it work for every Windows-release user.

## Actions
- Read assets/models/zari_weights.json (accuracy 0.7513, trained 2026-11-20), scripts/auto_retrain_service.py
  (chronological 80/20 split), earlier logs (2026-11-12: RF 85.2% top-1 but macro-F1 0.13, 93% of test = Edge).
- Engine process alive (C:\ZARI\ZariBackend.exe since 19:12); heartbeat fresh.
- Could not read Documents\ZARI_Data (training_status.json, engine_status.json, model_health.json):
  blockReadsOutsideWorkingDirectories. Asked user for /add-dir or to run Get-Content themselves.

## Outcome
Explained: honest time-split test, context-only features (no previous-app/sequence), one context -> several
apps, little data for rare apps. Top-3 is the metric that matters for preloading.

## Follow-ups
- Add previous-app / time-since-last-app features and retrain (offered).
- Bundle retrain as exe so other users' installs retrain without Python (offered).
- Live hit rate still unread.
