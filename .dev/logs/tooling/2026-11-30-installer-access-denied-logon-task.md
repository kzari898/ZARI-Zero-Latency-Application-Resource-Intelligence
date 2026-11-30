---
title: Installer "Access is denied" on Register-ScheduledTask (other laptop)
status: done
created: 2026-11-30
updated: 2026-11-30
area: tooling
---
## Request
Windows release install on another laptop failed with `Register-ScheduledTask : Access is denied` (0x80070005). What does it mean, and does the desktop shortcut appear?

## Actions
- Read scripts/windows-installer/Install.ps1, scripts/install_background_collector.ps1, scripts/build_windows_release.ps1.
- Probe on this PC (non-elevated): registering a task with `New-ScheduledTaskTrigger -AtLogOn` (no -User = any user) -> Access is denied; with `-User "$env:USERDOMAIN\$env:USERNAME"` -> OK. Probe tasks removed.
- Edited scripts/install_background_collector.ps1: logon trigger scoped to the current user.
- Copied the fixed script into windows-release/ZARI/scripts and re-zipped windows-release/ZARI-windows.zip (53.9 MB). No app/engine rebuild, so unpushed UI changes are not in the zip.

## Outcome
Cause: an all-users logon trigger needs admin. Install.ps1 runs with ErrorActionPreference=Stop, so the failure aborted the install before shortcuts were made: on that laptop there is no Desktop/Start shortcut and the engine task is missing (watchdog .vbs was already copied to Startup). Re-running Install.bat with the new zip fixes it; it stops old processes and overwrites files.

## Follow-ups
- Fix is not committed/pushed yet.
- Next full build_windows_release.ps1 picks the fix up automatically from scripts/.
