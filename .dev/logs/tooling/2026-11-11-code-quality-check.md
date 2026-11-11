---
title: Code quality check (Flutter, C#, Cloud Functions, scripts)
status: done
created: 2026-11-11
updated: 2026-11-11
area: tooling
---
## Request
Check the code quality of the rest of the codebase.

## Actions
- `flutter pub get --enforce-lockfile` (refreshed stale .dart_tool package config; lockfile unchanged).
- `flutter analyze`: first run 1,201 errors (all from stale package config) -> after pub get: **No issues found**.
- `flutter test`: **33/33 passed**.
- `dotnet build ZariBackend`: 0 errors, 2 CS1998 warnings (async without await) at `BackgroundDataCollector.cs:564` and `:622`.
- `functions/.eslintrc.js`: ecmaVersion 2018 -> 2020 (parser failed on `?.`). ESLint then: 101 errors, mostly style (max-len, indent, JSDoc, object-curly-spacing); 27 auto-fixable.
- `node --check` on backend/server.js and scripts/*.js; `py_compile` on scripts/*.py: all pass.

## Outcome
BUG: `functions/index.js` lines 21-26, 54, 191, 248, 332 call `functions.config()`, which **throws** in the installed firebase-functions 7.2.5 (verified). Any env var left empty (e.g. the unused OAuth vars) falls through to `config()` and crashes the function at load.

## Follow-ups
- functions.config() fixed - see logs/backend/2026-11-11-fix-functions-config-and-push.md.
- Optionally `eslint --fix` and relax `max-len` for HTML email templates.
- Fix the 2 CS1998 warnings.
