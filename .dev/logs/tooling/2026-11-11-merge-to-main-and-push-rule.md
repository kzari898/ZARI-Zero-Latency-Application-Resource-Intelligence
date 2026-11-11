---
title: Merge cleanup branch into main; standing "push = merge to main" rule
status: done
created: 2026-11-11
updated: 2026-11-11
area: tooling
---
## Request
"When I say push, you push and merge into main. Always."

## Actions
- Fast-forwarded `main` to `chore/repo-cleanup-2026-11-11` and pushed (`e4b5828..88211c0`).
- The fast-forward deleted from disk the files the cleanup had untracked: `functions/.env`, `backend/node_modules`, `ZariBackend/.vs`, and the tracked parts of `ZariBackend/bin|obj`.
- Restored them with `git restore --source=e4b5828 --worktree` (still untracked), rebuilt ZariBackend (0 errors), verified functions and backend deps load.
- Added the "push = merge to main" rule (and the restore lesson) to global `~/.claude/CLAUDE.md`.

## Outcome
`main` on GitHub has all work. Local files intact; working tree clean.

## Follow-ups
- Remote branch `chore/repo-cleanup-2026-11-11` can be deleted.
- `functions/.env` was restored from the last commit; re-check it if you edited it locally after that.
- Deploy functions; revoke SSH key; rotate SMTP/OAuth secrets.
