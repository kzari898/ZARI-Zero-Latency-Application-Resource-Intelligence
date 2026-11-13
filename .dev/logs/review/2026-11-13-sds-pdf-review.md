---
title: Review SDS + 60% Implementation PDF against the project (Word report)
status: done
created: 2026-11-13
updated: 2026-11-13
area: review
---
## Request
Check the whole project and the PDF in .dev/rough; list what must change in the PDF (exact location, what to do), including diagrams, tables and critical writing, and what is still remaining in the project. Deliver as a Word document in .dev/rough.

## Actions
- Read: .dev/INDEX.md, rough/README.md, the two 2026-11-12 backend logs.
- Extracted all 116 pages of `.dev/rough/thesis/...SDS + 60% Implementation.pdf` (pdftotext) and rendered 33 diagram/table/UI pages (PyMuPDF installed to the session scratchpad only) and inspected every UML figure.
- Checked code facts: pubspec.yaml, ZariBackend csproj + FeatureVector, PreloadPlanner, AppWarmer, ZARIActionEngine (zombie rule, gaming mode), ResourceSafetyGuard, GreenModeManager, Models.cs, sqlite_service.dart, firebase_service.dart (RTDB model sync + merge rule), cloud_sync_manager.dart, permissions wizard, router, scripts/auto_retrain_service.py; live data training_status.json, engine_status.json, model_health.json, launch_bench.json.
- Created `.dev/rough/ZARI_PDF_Review_Required_Changes.docx` (20 pages, landscape) and kept its generator `.dev/rough/thesis/make_pdf_review_docx.py`. Verified by exporting through Word to PDF and viewing pages.

## Outcome
Report sections: top-16 changes; page-by-page fixes Ch.1–4; replacement technical text; all 30+ figures reviewed; broken tables + FR renumbering + real DB schema; implemented-but-undocumented features; Chapter 5 test fixes; references/writing; real numbers; remaining project work.
Main findings: 40 °C vs code 50 °C; invented training metrics (real: 5,414 rows, RF top-1 84.9% < hour baseline 89.8%, live hit rate 2/15); RF is the deployed model (TFLite only in Flutter); pre-loading is file-cache warming, not suspended processes; OTP flow replaced by Firebase reset links; no References section and unverifiable citations; real email + password in test tables; Android/macOS leftovers; model sync not encrypted, RTDB not Storage; class/sequence/state diagrams out of date (swapped gaming messages, `&lt;` entities, Green Mode sink state).

## Follow-ups
- Decide per item in report Section 10: change code or change the PDF (model encryption, Wi-Fi-only sync, 85% rule, precision/recall).
- Verify or replace the four literature citations.
- Docstring in auto_retrain_service.py says 300 trees/balanced; real is 200 trees, no class weight.
