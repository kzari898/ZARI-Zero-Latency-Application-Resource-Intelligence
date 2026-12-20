---
title: Push 11-20 Dec work to main, without Claude credit
status: in-progress
created: 2026-12-20
updated: 2026-12-20
area: tooling
---
## Request
"push and remove yourself from contributer"

## Actions
- Committed the 11 Dec app fixes, Career Expo poster and cards, hosting rewrites and work logs, with no Claude co-author line.
- .gitignore: added /CV/ (phone numbers) and /Project recording/ (126 MB video, over GitHub's 100 MB limit).
- Scanned staged text for keys and phone numbers: none found.

## Outcome
- New commits no longer credit Claude.
- 39 of the 47 older commits on main still do. Removing those means rewriting history and force-pushing main.

## Follow-ups
- User to decide on the history rewrite (the repo is shared, so other clones would need a fresh clone).
