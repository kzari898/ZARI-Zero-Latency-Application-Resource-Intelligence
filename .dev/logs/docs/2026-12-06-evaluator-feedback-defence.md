---
title: Defence answers to evaluator feedback
status: done
created: 2026-12-06
updated: 2026-12-06
area: docs
---
## Request
Write a defence for each point of the evaluator's feedback (DNN choice, behaviour learning/preloading, installer + 2-3 week test, SQLite, sequence vs class diagram, table/figure references, diagram descriptions, related-system references, algorithms, no UserAuthentication algorithm).

## Actions
- Read logs: 2026-12-02 final report, 2026-11-30 model comparison, 2026-11-24 Windows release, 2026-11-30 installer access denied, 2026-12-04 evaluation ppt.
- Read build_report.py (related systems 1.8, class/sequence 3.4.1.2-3, algorithms 4.1.2) and diagrams.py (class names vs sequence lifelines).
- Counted in-text Table/Figure references (9 unique) against 27 tables and 69 figure pages.
- No files changed apart from this log.

## Outcome
Defence given in chat. Gaps still open in the report:
- Sequence lifelines "ContextAwareness" (class is ContextAwarenessService) and "Engine loop" (class is Program); UI screens drawn as lifelines are not in any class diagram.
- Only 9 in-text Table/Figure references.
- Related systems "RAM cleaners" and "Task Manager" rows have no citation.
- Held-out top-1 41.9% is below the 45.5% majority baseline (top-3 63.0%, live hit rate 75.6%).
- Second-laptop install is from 2026-11-30, so under 2 weeks of data there.

## Round 2 (2026-12-06): fix the gaps, rebuild Word + PDF
### Actions
- Backed up generators and the previous docx/pdf to the session scratchpad.
- Found hand edits in the 6 Dec docx (made after the last build): Appendices A–E removed, plagiarism screenshot added to Chapter 8. Extracted the image to build_complete_report/img/plagiarism_report.png and changed build_report.py to match (appendices dropped, image added, 3 "see Appendix A/D/E" sentences reworded).
- diagrams.py: sequence lifelines renamed to real classes (ContextAwarenessService, Program, OnboardingScreen, PermissionsWizardScreen, DashboardScreen, GreenModeScreen); externals/files marked «external»/«file»; messages aligned with class methods (GetCurrentContext, syncBehavioralLogs/syncContextSnapshots, syncModelWithConflictResolution, CheckAndApplyGamingOptimization, EngineStatusService.read); Flutter class diagram gained the 4 «boundary» screen classes and markLogsSynced/markSnapshotsSynced. Regenerated cls_flutter + 6 sequence figures.
- rlib.py: every figure description now starts with "Figure n shows …"; every captioned table gets a "Table n lists/is …" sentence above it (mockups: "Figure x shows Mockup Mn; Table y lists …").
- build_report.py: citations in the related-systems table ([5], [19], [5], [18], [2], [3]); new refs [18] Process Explorer, [19] RAMMap (Microsoft Sysinternals); intro paragraph mapping sequence lifelines to Figures 3.11–3.13.
- Rebuilt docx, ran finalize.ps1: 134 pages, no blank pages, all 115 figure/table captions referenced in text.

### Outcome
Points 5, 6 and 8 of the evaluator feedback are now addressed in .dev/rough/thesis/doc/complete document/ZARI Final Report.docx/.pdf.

## Follow-ups
- The Turnitin result (5%) was generated on the earlier text; regenerate if the supervisor wants it on the final version.
- Chapter 8 still says the report "is to be generated … and attached here" next to the attached report.
