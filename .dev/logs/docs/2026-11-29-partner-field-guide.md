---
title: ZARI Field Guide for the project partner (artifact)
status: done
created: 2026-11-29
updated: 2026-11-29
area: docs
---
## Request
Teach the project partner (knows DSA and basic HTML forms, no ML or architecture background) what we built and why, from 0 to 100, with new words explained right away, diagrams/animations and examples, without losing accuracy.
(The same message also contained a pasted note asking to redesign Scheduler and Green Mode and fix spacing/alignment on every screen. Not acted on; waiting for the user to confirm.)

## Actions
- Read: .dev/INDEX.md, logs (project review, implement recommendations, preload count/verifier, open apps/pre-launch, retrain install check, SDS review, 2026-11-29 backend log), README.md, graphify-out/GRAPH_REPORT.md (head), ZariBackend/Program.cs, FeatureVector.cs, PreloadPlanner.cs, parts of ResourceSafetyGuard.cs, ZARIActionEngine.cs (zombie rule), BackgroundDataCollector.cs, scripts/auto_retrain_service.py (RF params, split, labels, Keras layers), pubspec.yaml, lib/services (Firebase paths, sqlite tables), ZariBackend/Models.cs (DbSets).
- Wrote a single HTML page in the session scratchpad (not in the repo) and published it as a private claude.ai artifact: 19 chapters (idea, cold vs warm start, architecture, data, 14 features, random forest, neural network, honest testing, 3 s loop, preload planner, warming, hit rate + notifications, guards, Flutter, storage/Firebase, startup/tests/release, code map, known limits, quiz).
- Interactive parts: launch race (real bench numbers), 24 h clock for sin/cos features, toy decision tree + 5-tree vote, network diagram, random vs chronological split, top-k accuracy bars (training_status top_k), loop stepper, preload planner calculator (same rule as PreloadPlanner: remove open, renormalise, top N, 10% floor).

## Outcome
Done. Artifact is private to the user until they share it. No project files changed apart from this log and INDEX.

## Follow-ups
- Toy tree, planner scores and the snapshot rows are marked as examples; real figures (accuracy, launch times, thresholds) are from code and logs as of 2026-11-29 and will drift after retrains.
- Scheduler / Green Mode redesign + spacing pass: done, see logs/frontend/2026-11-29-scheduler-green-redesign-spacing-pass.md.
