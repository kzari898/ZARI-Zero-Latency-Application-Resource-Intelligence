---
title: Set up the .dev work-log system (global rule + this project)
status: done
created: 2026-11-11
updated: 2026-11-11
area: tooling
---
## Request
Keep logs of all work in a `.dev/` folder in every project; read it before each task and update it after; index logs via subfolders and md files with status/created/updated dates.

## Actions
- Edited `~/.claude/CLAUDE.md` (global, loaded in every Claude Code session) with the `.dev` rules and log format.
- Created `.dev/INDEX.md`, `.dev/logs/{tooling,cleanup}/`, `.dev/rough/`.

## Outcome
Rule is active for all future Claude Code sessions on this machine/account.

## Follow-ups
- Optional: a UserPromptSubmit hook to remind Claude of the rule on every message.
