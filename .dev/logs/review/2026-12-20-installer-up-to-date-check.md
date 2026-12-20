---
title: Does ZARI-Setup.exe include all the latest changes?
status: done
created: 2026-12-20
updated: 2026-12-20
area: review
---
## Request
"is the setup of this project included all the changes done last"

## Actions
- Read (no code edits): INDEX, rebuild-installer, no-notifications and career-expo logs, build_windows_release.ps1.
- Compared file dates with exe/ZARI-Setup.exe (11 Dec 13:19): nothing in lib, ZariBackend, scripts, assets, windows or pubspec is newer.
- Checked the installed copy in %LOCALAPPDATA%\Programs\ZARI: app and engine dated 10 Dec 05:20.

## Outcome
- Yes: the installer is current. Later changes are only docs, poster, video and Firebase Hosting (not part of the app).
- This PC still runs the 10 Dec install, without the 11 Dec app fixes.
- Checked by file dates plus the 11 Dec package check; the installer was not run or rebuilt.

## Follow-ups
- Run exe/ZARI-Setup.exe on this PC to get the 11 Dec fixes.
- The 11 Dec app fixes (5 files in lib/) are still uncommitted.
