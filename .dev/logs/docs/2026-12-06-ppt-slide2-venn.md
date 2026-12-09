---
title: Redesign PPT slide 2 as two-member Venn
status: done
created: 2026-12-06
updated: 2026-12-06
area: docs
---
## Request
Redesign slide 2 (Project Team & Roles) of `.dev/rough/thesis/doc/complete document/ZARI Presentation.pptx` as two boxes (one per member, with their existing details) that intersect, with "Testing & Requirements" in the intersection.

## Actions
- Unpacked the deck in the session scratchpad and rebuilt `ppt/slides/slide2.xml` with a script (shapes + matching auto-play zoom animation timing).
- Split decided by user: Huzaifa = Flutter app, Firebase; Zarmaan = C# engine, ML pipeline; overlap = Requirements (SRS, mockups, UML) + Testing & CI (217 tests, 4 CI jobs).
- Supervisor card reduced to one line under the boxes. Role text changed to "Co-developer, full stack" (dropped "equal share across every module", which now contradicts the split).
- Validated with the pptx skill validator (passed) and rendered via PowerPoint export to check layout.
- Overwrote `ZARI Presentation.pptx`; backup of the previous version kept in the session scratchpad only.

## Outcome
Slide 2 is now a two-box Venn diagram. Other slides untouched.

## Follow-ups
- The deck was open in PowerPoint during the edit; do not save the old open copy over the new file.
- Speaker notes for slide 2 were not changed; review them for the old "equal share" wording.
- `.dev/INDEX.md` could not be updated in this session (read access outside the working folder is blocked); add this log to it.
