---
title: Rebuild windows-release and ZARI-Setup.exe with the 10–11 Dec changes
status: done
created: 2026-12-11
updated: 2026-12-11
area: tooling
---
## Request
"the setup installer and windo release should have the changes done in the last few days"

## Actions
- Checked processes: only the installed engine (%LOCALAPPDATA%\Programs\ZARI\engine) was running, so nothing could lock windows-release.
- Ran scripts/build_windows_release.ps1 via powershell.exe (log in scratchpad): flutter build windows --release + dotnet publish.
  Exit 0. windows-release/ZARI-windows.zip 53.5 MB (13:18) and exe/ZARI-Setup.exe 53.5 MB (13:19).
- Verified the package:
  - app.so has the 11 Dec fixes ("Time and device context"), the profile-type step and Engine learned
  - no screenshot code (ZARI_SHOT_ROUTE_FILE absent)
  - engine exe 10 Dec 05:20 = last ZariBackend commit, and no .cs file is newer
  - packaged auto_retrain_service.py has prev_app_2
  - engine\models is empty, so a new user starts blank
- build\windows\x64\runner\Release is the normal app again (the screenshot build was overwritten).

## Outcome
Installer and release zip now contain:
- 10 Dec: user classes, last-2-apps model, Engine learned fix, default 5 pre-loads, installer changes
- 11 Dec: the uncommitted app fixes (permissions screen theme, local time, model text, onboarding switches)

## Follow-ups
- The 11 Dec app fixes are still uncommitted; the installer was built from the working tree.
- This PC still runs the older install until exe/ZARI-Setup.exe is run again.
