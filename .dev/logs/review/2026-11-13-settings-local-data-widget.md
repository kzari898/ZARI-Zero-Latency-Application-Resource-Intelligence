---
title: Explain Settings "Local data, model & backup" widget (DB path)
status: done
created: 2026-11-13
updated: 2026-11-13
area: review
---
## Request
Explain the Settings widget that shows local data, a path, and DB info.

## Actions
Read: settings_screen.dart (_DataToolsCard), sqlite_service.dart (getStats, optimize, _dbName). Listed zari*.db files in the repo.

## Outcome
Explained. Found: the app DB is `<working dir>\.dart_tool\sqflite_common_ffi\databases\zari_local.db` (sqflite_ffi default), here inside the repo's .dart_tool.

## Follow-ups
- Risk: `flutter clean` deletes .dart_tool -> wipes local settings/history/schedules; a release exe started from another folder gets a different, empty DB. Fix offered: move the DB to a fixed per-user folder (e.g. %APPDATA%\ZARI) with a one-time copy of the old file.
