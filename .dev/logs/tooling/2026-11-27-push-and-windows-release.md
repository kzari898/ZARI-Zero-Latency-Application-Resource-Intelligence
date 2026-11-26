---
title: Push UI redesign to main; rebuild Windows release
status: done
created: 2026-11-27
updated: 2026-11-27
area: tooling
---
## Request
"push and latest window release"

## Actions
- Staged all work (UI redesign rounds 1-2 + the 2026-11-26 revamp, video removal); secret scan: one false positive (route name `forgotPassword`), nothing committed with secrets. `.taste-skill/*.json` ignored by the existing `*.json` rule.
- Commit 3ee8bcb on ui-motion; main fast-forwarded to it; pushed origin/main.
- `scripts/build_windows_release.ps1`: first run failed in flutter_assemble (transient, right after the branch switch rewrote files); a direct `flutter build windows --release` passed, the script re-run passed.
- `gh` CLI not installed, so no GitHub Release was published (same as the previous release: local package only).

## Outcome
- `windows-release/ZARI-windows.zip` 56.4 MB (was 73.6 MB; opening video removed), folder `windows-release/ZARI/{app,engine,scripts}` + Install/Uninstall.
- Checks: packaged `ZariBackend.exe --check-model` exit 0 (0.27 ms/prediction); Install/Uninstall + background-collector scripts parse; packaged app ran 10 s, then closed.
- Installer not run on this PC (would re-point the live scheduled task).

## Follow-ups
- Installed copies (from the 2026-11-24 package) stay old until Install.bat is run again from the new zip.
- Still open: ZARI's exe is named code.exe like VS Code (see 2026-11-27 layout log).
