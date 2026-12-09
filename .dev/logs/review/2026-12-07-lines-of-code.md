---
title: Lines of code count
status: done
created: 2026-12-07
updated: 2026-12-07
area: review
---
## Request
Count how many lines of code the project has.

## Actions
- Ran `git ls-files` + `wc -l` over tracked source files (dart, cs, py, ps1, cpp, h, cc, js, kt, swift), excluding .dev/, assets/, build/.

## Outcome
- Total: 185 files, 45,540 lines (raw lines, blanks and comments included).
- By language: Dart 31,474 | C# 8,189 | Python 2,631 | C++ 993 | PowerShell 893 | JS 818 | other 542.
- By folder: lib 30,246 | ZariBackend 7,258 | scripts 2,852 | test 1,228 | windows 1,222 | ZariBackend.Tests 931 | functions 577 | friends 465 | model_comparison 448 | linux/macos/ios/android 313.
- Tests (test + ZariBackend.Tests): 2,159 lines.

## Follow-ups
None.
