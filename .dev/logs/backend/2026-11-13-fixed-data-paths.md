---
title: Fixed data locations (app DB out of .dart_tool, real Documents folder everywhere)
status: done
created: 2026-11-13
updated: 2026-11-13
area: backend
---
## Request
Fix the app DB living in .dart_tool, and find/fix any similar problems.

## Actions
- sqlite_service.dart: DB now at %APPDATA%\ZARI\zari_local.db (databaseFile); one-time copy of the old .dart_tool DB incl. -wal/-shm (main file last, partial copy removed on error, old file kept) via migrateLegacyDb. Test: test/services/db_location_test.dart (2).
- New lib/services/zari_data_dir.dart (zariDataDir/zariDataFile via path_provider = SHGetKnownFolderPath Documents; verified it equals C# MyDocuments on this PC).
- app_prefs_service.dart: inference-history bridge, live hit rate, training_status (2 places) and publishBackendSettings use it instead of hard-coded USERPROFILE\OneDrive\Documents / USERPROFILE\Documents; removed fallbacks to stale C:\ZARI\zari.db and C:\ZARI\training_status.json (Aug 2026 copy, not the engine's DB).
- engine_status_service.dart: same helper.
- scripts/auto_retrain_service.py: Documents/Desktop via SHGetFolderPathW (CSIDL_PERSONAL / DESKTOPDIRECTORY) instead of %OneDrive%; docstring.
- Program.cs: startup line printed C:\ZARI\zari.db, the real engine DB is Documents\ZARI_Data\zari.db (ZariContext).
- Checked, fine: engine uses AppContext.BaseDirectory/MyDocuments only; tflite_inference / context_collector / firebase_service already resolve Documents correctly; watchdog uses SpecialFolders.
- Left: scripts/read_doc.py, read_pdf_text.py, train_model.py (personal/legacy tools, hard-coded paths with fallback).
- Tests: flutter analyze clean, Flutter 79/79, C# 71/71, dotnet build -warnaserror clean, Python 7/7 (unittest; pytest not installed). Engine not redeployed (only a console line + dead code changed).

## Outcome
Done. The app copies its DB to the new place on the next start.
Pushed: all 2026-11-13 work committed on main as 9586d46 (secret scan clean) and pushed (83c7cf6..9586d46). PowerShell push failed (no credential prompt), Git Bash push via credential manager worked. CI not checked (gh CLI not installed).

## Follow-ups
- Correction to the earlier answer: engine DB is Documents\ZARI_Data\zari.db, not C:\ZARI\zari.db.
- C:\ZARI\zari.db(-wal/-shm) and D:\ZariEngine are unused leftovers; the user may delete them.
- Old DB in .dart_tool can be deleted after confirming the app shows the settings.
