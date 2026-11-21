---
title: Install find-skills skill globally
status: done
created: 2026-11-22
updated: 2026-11-22
area: tooling
---
## Request
Install the find-skills skill for all projects.

## Actions
- Ran `npx -y skills add vercel-labs/skills --skill find-skills -g -a claude-code -y` from the home folder.
- Installed to `~/.claude/skills/find-skills/SKILL.md` (source copy in `~/.agents/skills/find-skills`).
- Read SKILL.md: instructions only (search with `npx skills find`, install with `npx skills add`), no scripts.

## Outcome
find-skills is installed at user level, so it is available in every project. Claude Code picked it up straight away.
Security scan from the installer: Gen Safe, Socket 0 alerts, Snyk Med Risk (the skill tells the agent to run `npx skills add`, which installs third-party code).

## Follow-ups
- Review any skill it suggests before installing; installed skills run with full agent permissions.
