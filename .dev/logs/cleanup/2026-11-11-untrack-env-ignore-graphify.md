---
title: Untrack functions/.env, gitignore graphify-out
status: done
created: 2026-11-11
updated: 2026-11-11
area: cleanup
---
## Request
Follow-ups 2 and 3 from the repo cleanup.

## Actions
- `git rm --cached functions/.env` (file kept on disk; already matched `*.env` in .gitignore).
- Created `functions/.env.example` with variable names only (no values), un-ignored via `!functions/.env.example`.
- Added `graphify-out/` to `.gitignore`.

## Outcome
`.env` leaves git tracking on the next commit. It is still in history (commits f38f3ba, e4b5828).

## Follow-ups
- Rotate the Gmail app password and Google OAuth client secret / refresh token that were in `functions/.env`.
