---
title: FYP evaluation PowerPoint deck
status: done
created: 2026-12-04
updated: 2026-12-04
area: docs
---
## Request
Build a PPT following the evaluation guidelines (title & team, problem, solution, modules, architecture, tools, module completion status, APIs/ML/services, LLM usage & contribution), styled after 5 Facebook reels, with content from the final report.

## Actions
- Read: `.dev/rough/thesis/doc/complete document/ZARI Final Report.docx` (text extracted to scratchpad), `project overview/ZARI Project Overview.html`, screenshot `project overview/img/01_dashboard.png`.
- Facebook reel links: fetch returned only a login wall, so no style could be taken from them.
- Asked user: roles = shared equally; LLM tools = GitHub Copilot, ChatGPT, Gemini.
- Created: `.dev/rough/thesis/doc/complete document/ZARI Presentation.pptx` (13 slides, pptxgenjs, teal theme), generator `project overview/build_presentation.js`.
- Validated with the pptx skill validator (passed); rendered every slide with PowerPoint and fixed layout issues.

- Round 2 (user: "no animations and nothing from the links"): downloaded the 5 reels with yt-dlp (scratch venv, user approved) and read frames. All are infographic-template reels (radial petal lists, hub-and-spoke circles, chevrons on a rod, numbered gears, WELCOME/THANK YOU slides with wavy ribbons, elements building in one by one).
- Redesigned slides 4 (chevrons on a rod), 5 (radial petal spinner with 11 modules), 7 (hub-and-spoke tech stack), 12 (gear chain), 1 and 13 (wavy ribbons, glowing THANK YOU).
- Added `project overview/animate_presentation.ps1`: PowerPoint COM adds smooth-fade transitions and auto-playing build animations (fade, faded zoom, wipe, spinner for the petal group, spin on gears) from `anim|order|effect|id` shape tags set in `build_presentation.js`.

## Outcome
13-slide deck: title, team, problem/actors, solution, 11 modules, architecture diagram, tools, completion status (2 slides), measured results + model-comparison chart, APIs/ML/services, LLM usage & contribution, closing. Speaker notes on each slide.

## Follow-ups
- Completion % per module are estimates derived from the report's Future Work; the team should confirm them.
- Figures follow the final report (75.6% live hit rate, 0.37% CPU); the project overview PDF has newer ones (66.5%, 0.19%).
- Git history shows most commits co-authored by Claude Code, but the LLM slide lists only Copilot, ChatGPT, Gemini, as the user specified.
