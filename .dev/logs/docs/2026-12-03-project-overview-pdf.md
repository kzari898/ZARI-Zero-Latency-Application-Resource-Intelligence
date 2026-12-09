---
title: Complete project overview PDF (every feature, workflows, architecture)
status: done
created: 2026-12-03
updated: 2026-12-03
area: docs
---
## Request
Go through the complete project, explain every feature in detail, and produce a document covering every aspect (workflows, architecture) as a PDF, stored in a folder named "project overview" inside "complete document".

## Actions
- Read: .dev/INDEX.md, logs (final report, field guide, 1 Dec backend/review logs), ZariBackend/Program.cs, PreloadPlanner.cs, ResourceSafetyGuard.cs, FeatureVector.cs, and headers/constants of all other engine modules (PredictionEngine, ModelHealth, AppWarmer, HeavyAppPrelauncher, ZARIActionEngine, BackgroundDataCollector, ContextAwarenessService, CloudSyncManager, LocalDataManager, ToastLauncher, InstalledApps, AppLocator, EngineStatus, LaunchScorer, SystemProbes, EnergyMonitor, Models.cs); scripts/auto_retrain_service.py (pipeline, features, RF params, distillation, install check); model_comparison/README.md; lib/ screens + services headers, router, pubspec.yaml, sqlite tables, Firestore paths, firestore.rules, functions/index.js, windows/runner/flutter_window.cpp channels, installer/release/watchdog scripts, friends/README.md, .github/workflows/ci.yml.
- Live data (read-only): Documents\ZARI_Data\training_status.json, engine_status.json, launch_bench.json.
- Ran tests: dotnet test ZariBackend.Tests 101/101; python unittest scripts/tests 14 OK; flutter test 102 passed.
- Created .dev/rough/thesis/doc/complete document/project overview/: ZARI Project Overview.html (source, 8 inline SVG diagrams + 1 chart), ZARI Project Overview.pdf (38 pages, A4, Edge headless print), img/ (17 screenshots copied from build_complete_report/shots, captured 2 Dec from the current release).

## Outcome
PDF covers: one-page summary, architecture + shared-folder contract, main loop, context collection + 14 features, both models + fallback + model health, preload planner, cache warming, IDE pre-launch, notifications + zari: security, app locator/installed scan, safety guard, Green Mode, scheduler, gaming, zombies, Smart/Strict, live hit rate, retraining pipeline + honest testing + install check + model comparison, auth/onboarding/reset/sync/encrypted backup/model sync, every screen with screenshots, assistant, data model, deployment + CLI, tests + CI, measured results, known limits, settings reference, code map, glossary.

## Follow-ups
- Inconsistencies found (documented in chapter 17, not changed): Profile "Model accuracy 89.0%"; Settings "12 Context Features" (forest uses 14) and "90%+ accuracy" text; native channel always reports is_zombie=false; stale comments in action_engine_service.dart / system_monitor.dart (CREATE_SUSPENDED, 40 °C); AssistantService (Gemini) and Cloud Functions not used by the app.
- Live numbers (hit rate 66.5%, model metrics) are as of 3 Dec 2026 02:20 and will drift.
