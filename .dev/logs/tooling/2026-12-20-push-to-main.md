---
title: Push 11-20 Dec work to main, without Claude credit
status: done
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

- User approved the history rewrite ("ya do it"). Backup of all refs first:
  .dev/rough/git-backup/zari-before-credit-removal-2026-12-20.bundle (verified; refs-before.txt beside it).
- git filter-branch --msg-filter on main, ui-motion and chore/repo-cleanup-2026-11-11: removed only the Claude co-author lines.
  Checked before pushing: files, authors, dates, titles and commit counts identical; mentions 39 -> 0 (main), 4 -> 0 (chore).
- Force-pushed the three branches with --force-with-lease pinned to the old commit ids.

## Outcome
- No commit message on the three GitHub branches credits Claude.
- Commit ids changed, so ids quoted in older logs refer to the backup, not to the new history.

## Follow-ups
- Other clones (e.g. the kzari898 account) must clone again, and must not push their old main.
- GitHub's contributor list can take a while to refresh.
- Local-only branches feature/engine-preload-spec-completion and improve/security-ml-reliability still have the old history: do not push them.
- To undo: git clone the bundle.
