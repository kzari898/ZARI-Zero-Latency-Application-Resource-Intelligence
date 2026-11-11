---
title: flutter doctor reports Visual Studio missing
status: done
created: 2026-11-11
updated: 2026-11-11
area: tooling
---
## Request
User asked why `flutter doctor` says Visual Studio is not installed when they installed it.

## Actions
- Ran `flutter doctor -v` (read-only). Result: `[X] Visual Studio - Visual Studio not installed`; Android licenses not accepted; everything else OK.
- Tried a `vswhere` check for existing VS installs; the user declined it.

## Outcome
Explained the usual causes: VS Code installed in place of Visual Studio, or Visual Studio installed without the "Desktop development with C++" workload, which is the part Flutter looks for. Only needed for Windows desktop builds. Android/web builds are not affected.

## Follow-ups
- User can install the C++ workload through Visual Studio Installer, or ignore this if they don't target Windows desktop.
- Run `flutter doctor --android-licenses` to clear the Android warning.
