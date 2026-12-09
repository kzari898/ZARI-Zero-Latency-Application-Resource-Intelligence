---
title: Which libraries the tests use
status: done
created: 2026-12-08
updated: 2026-12-08
area: review
---
## Request
How was testing done, and with which library?

## Actions
- Read ZariBackend.Tests/ZariBackend.Tests.csproj, .github/workflows/ci.yml, pubspec.yaml (dev_dependencies).
- Listed test files in test/, ZariBackend.Tests/, scripts/tests/; grepped test/ for mockito/faker imports (none).

## Outcome
- Flutter/Dart: flutter_test (19 files in test/), run by `flutter test`.
- C# backend: xUnit 2.9.2 + Microsoft.NET.Test.Sdk, run by `dotnet test ZariBackend.Tests`.
- Python retrain pipeline: built-in unittest (scripts/tests), run by `python -m unittest discover`.
- Cloud Functions: ESLint + `node --check` only, no unit tests.
- All four run in GitHub Actions CI (.github/workflows/ci.yml).
- mockito and faker are in dev_dependencies but no test imports them.

### Follow-up: Chapter 5 of the final report
- Read (python-docx, read-only) Chapter 5 of .dev/rough/thesis/doc/complete document/ZARI Final Report.docx (newest, 2026-12-06 02:20).
- 5.1 Unit: xUnit (C#), flutter_test (Dart), unittest (Python); tables name the real test methods.
- 5.2 Functional: manual, on the Windows release build, 2 Dec 2026 (same session as the screenshots); Firebase-dependent cases cite automated tests.
- 5.3 Business rules: decision-table technique + boundary values, cases backed by the unit tests.
- 5.4 Integration: the same automated suites (engine_link_test, SettingsAndProbesTests, ForestModel parity fixture from scikit-learn).
- 5.5 Evaluation: live figures from engine_status.json / training_status.json.
- CI: GitHub Actions runs all suites on every push.

## Follow-ups
- Optionally remove unused mockito/faker from pubspec.yaml.
