---
title: Is the Windows release for ARM? (no, x64)
status: done
created: 2026-12-02
updated: 2026-12-02
area: review
---
## Request
"Is this for arm or what?" - which CPU architecture the Windows release targets.

## Actions
- Read .dev/INDEX.md, 2026-12-01 release log, scripts/build_windows_release.ps1, ZariBackend/ZariBackend.csproj, .github/workflows/ci.yml (read only).

## Outcome
x64 only: engine is `RuntimeIdentifier win-x64`; Flutter app copied from build/windows/x64. Runs natively on Intel/AMD; on Windows-on-ARM it runs under Windows 11 x64 emulation (Prism).

## Follow-ups
- Native ARM64 build only if a target laptop is Snapdragon and emulation proves too slow (needs win-arm64 publish + Flutter arm64 build on an ARM machine).

## Follow-up check (same day)
- This dev laptop: Intel Core i5-1135G7, PROCESSOR_ARCHITECTURE=AMD64 -> x64, release runs natively.
