---
title: App size on disk and RAM use
status: done
created: 2026-12-06
updated: 2026-12-06
area: review
---
## Request
How big is the whole app, and how much RAM does it use?

## Actions
- Measured `windows-release/` (du), `C:\ZARI` (dev engine deploy), `build/windows/x64/runner/Release`, user data in AppData.
- Read the RAM of the running `ZariBackend.exe` (Get-Process).
- Opened `windows-release/ZARI/app/code.exe` for 24 s, sampled RAM every 6 s, then closed it.

## Outcome
- Download zip: 54 MB. Unzipped release: 131 MB (app 52 MB + engine 79 MB; engine is one self-contained .NET exe, 77 MB).
- User data: about 10 MB (DB, logs, models), grows with the activity log; `C:\ZARI\zariengine.log` was 13 MB.
- RAM: engine about 58 MB private / 135 MB working set (always running). UI about 690-700 MB after start-up (peak about 820 MB at 6 s), only while the window is open.

## Follow-ups
- UI RAM is high for a Flutter app; worth profiling (images/animations, Firebase SDK) if it matters.
- `C:\ZARI\ZariBackend.prev.exe` (77 MB) is an old copy that can be deleted.
