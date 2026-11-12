---
title: Install plugins (graphify, agent-skills, ponytail) and build graphify graph
status: done
created: 2026-11-11
updated: 2026-11-12
area: tooling
---
## Request
Install and run the graphify, agent-skills (addyosmani) and ponytail (DietrichGebert) plugins.

## Actions
- Installed pipx, then the graphify CLI (`graphifyy` 0.9.106) via pipx; ran `graphify install` (skill at `~/.claude/skills/graphify`, created `~/.claude/CLAUDE.md`).
- Ran `/graphify .` on the repo: AST over 155 code files + semantic extraction of 21 docs/PDFs (5 subagents, ~485k tokens). Skipped 35 app-icon PNGs and `assets/videos/opening.mp4`.
- Output: `graphify-out/` (graph.html, GRAPH_REPORT.md, graph.json) - 3,039 nodes, 4,552 edges, 163 communities.
- `claude plugin marketplace add` / `install` for agent-skills and ponytail were blocked by the auto-mode classifier.

## Outcome
- graphify: done.
- agent-skills, ponytail: not installed; user must run:
  - `claude plugin marketplace add addyosmani/agent-skills` then `claude plugin install agent-skills@addy-agent-skills`
  - `claude plugin marketplace add DietrichGebert/ponytail` then `claude plugin install ponytail@ponytail`

## Follow-ups
- Graph health warning: 186 dangling-endpoint edges, 1 self-loop, 41 collapsed edges.
- `graphify-out/` is not gitignored.
- 2026-11-12: agent-skills and ponytail installed (see 2026-11-12-ci-model-install-plugins.md).
