---
title: Evaluation prep: code map, tools/design, test map, database guide
status: done
created: 2026-12-08
updated: 2026-12-08
area: docs
---
## Request
Prepare for the FYP evaluation rubrics: (2) module → feature → central file map in Word heading form,
(4) tools/technologies/APIs with design justification and deviations, (5) test map with every test's location
and how to run it, plus a visual database explanation (what is stored where, how to show tables and relations).
User confirmed: use the 11 report modules (not 18); no blockchain in this project (dropped).

## Actions
- Read: .dev/INDEX.md, logs (code-location-map, final report, evaluator defence, device data inventory, evaluation ppt),
  scope modules (.dev/rough/thesis/doc/extracted_document_content.md), build_report.py section 1.7.
- Grepped/read across ZariBackend/*.cs, lib/services, lib/screens, windows/runner/flutter_window.cpp,
  scripts/auto_retrain_service.py, firestore.rules, database.rules.json, pubspec.yaml, csproj files, ci.yml.
- Ran tests: dotnet test ZariBackend.Tests 101/101, flutter test 102 passed, python unittest 14 OK.
- Read live DBs read-only (zari.db in OneDrive\Documents\ZARI_Data, %APPDATA%\ZARI\zari_local.db) for table names,
  row counts and to test the demo SQL queries.
- Created generator .dev/rough/thesis/build_evaluation_prep/make_eval_docs.py (python-docx + PyMuPDF figures).
  Line numbers are looked up from search text at build time (build fails if not found); test lists are parsed from the test files.
- Created in .dev/rough/thesis/doc/evaluation prep/ (docx + pdf, TOC refreshed with Word COM):
  1 - Module Feature Code Map (15 p), 2 - Tools Technologies APIs and Design (6 p), 3 - Test Map (10 p), 4 - Database Guide (7 p).
- No project code changed.

## Outcome
Docs use Heading 1 = module, Heading 2 = feature; every file:line is a vscode:// link (Ctrl+click opens the line).
Bugs / gaps found while tracing (not fixed, reported to user):
- lib/services/app_prefs_service.dart:563 publishes green_mode as `== 'true'` but the app stores '1'/'0',
  so the engine never sees Green Mode on (Module 10 broken end to end). Fix: `== '1'`.
- windows/runner/flutter_window.cpp:311 always sends is_zombie=false (and cpu_percent=0.0), so the Zombie screen
  never lists anything; engine zombie cleanup (ZARIActionEngine.ManageAppState) only runs when gaming mode starts.
- Green Mode does not pause preloading in the engine (report says it does); temperature is estimated.
- app_settings stores backup_key_<uid> (derived AES key) in plaintext locally; demo query filters it out.
- Engine tables UserPreferences / PredictionSchedules unused; empty legacy `context_snapshots` table in zari.db.

## Round 2 (2026-12-08): fix bug 1 (Green Mode) and bug 2 (zombie flag)
### Actions
- lib/services/green_mode_service.dart: public `key`, `encode(bool)`, `isOn(String?)`; toggle/_loadFromDb use them.
- lib/services/app_prefs_service.dart: publishBackendSettings uses `GreenModeNotifier.isOn(...)` (was `== 'true'`); imports green_mode_service.
- test/services/engine_link_test.dart: new test "Green Mode as stored by the switch is read back as on/off for the engine".
- windows/runner/flutter_window.cpp getRamMetrics: IsHungAppWindow per pid; real CPU % from GetProcessTimes deltas between polls
  (static prev map, / cores); is_zombie = hung && cpu < 1%; status "zombie"; zombies sorted first so the 50-row cap never hides them.
- Ran: flutter analyze (no issues), flutter test (103 passed), flutter build windows --release (built build\windows\x64\runner\Release\code.exe).
- Tried a live hung-window check from the agent shell: child processes get no visible desktop there, so the window never appeared.
  Saved the check as `.dev/rough/thesis/doc/evaluation prep/hung_window.ps1` for the user to run.
- make_eval_docs.py: module map, weak spots and test map updated for the fixes; docs rebuilt, TOCs/PDFs refreshed.
### Outcome
Both bugs fixed in code; Green Mode contract covered by a test; zombie/CPU detection compiled but only verified by build, not by a live run.

## Follow-ups
- Run hung_window.ps1 with the new build open on the Zombie screen to confirm it is listed (and the RAM screen CPU column is non-zero).
- windows-release/ and the installer still contain the old build; rebuild with scripts/build_windows_release.ps1 if the demo uses them.
- Install DB Browser for SQLite for the live DB demo (winget install DBBrowserForSQLite.DBBrowserForSQLite).
- Re-run make_eval_docs.py after code changes, then refresh TOCs in Word.
