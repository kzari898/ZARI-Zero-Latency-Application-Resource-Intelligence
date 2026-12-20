---
title: Final report: every UI screen, split + merged class diagrams, all diagrams checked, stale facts and app fixes
status: done
created: 2026-12-11
updated: 2026-12-11
area: docs
---
## Request
"fix everything also do the doc add the screens done earlier ... correct the diagrams ... class diagram first divide separate
for backend frontend database then merge them on the next page ... add everything of UI add every pic"

## Actions
- Screenshots (fresh, 11 Dec build): `.dev/rough/thesis/build_complete_report/shots/`. Screenshot-only entry point
  `build/shot_main.dart` (dry-run profile, route from ZARI_SHOT_ROUTE_FILE), built to build\windows\x64\runner\Release.
  Email / UID masked with PIL on 10_profile(_b,_c), 11_settings_b/_c, 13_security. Deleted shots/tmp_x.png.
  20–25 (welcome, sign-in, create account) reused from 2 Dec: unchanged screens.
- App fixes found while capturing (uncommitted; flutter analyze clean):
  - lib/screens/auth/permissions_explanation_screen.dart: theme background + readable title in dark mode
  - lib/services/engine_status_service.dart: updatedAt .toLocal()
  - lib/screens/profile/profile_screen.dart, lib/screens/settings/settings_screen.dart: model text = time + device context
  - lib/screens/profile/profile_onboarding.dart: permission switches left off now turn their feature off
- Tests 11 Dec: flutter test 108, dotnet test 111, python unittest 17 = 236 pass.
- build/diag.py: real dashed lines (PyMuPDF ignores stroke-dasharray, so every "dashed" edge had rendered solid).
- build/diagrams.py: new cls_engine (backend), cls_flutter (frontend), cls_data (database), cls_overall (merged), all checked
  against the code; fixed uc_user, uc_engine, arch_conceptual, arch_layers, act_auth (rewritten), act_context, act_safety,
  act_preload, act_retrain, act_green, seq_green, st_system, seq_preload (rewritten), seq_auth (rewritten);
  charts chart_topk (10 Dec model), chart_closed (new), chart_live (2 Dec vs 11 Dec). cls_block.py staging file deleted.
- build/build_report.py: 115 checked text replacements (script in scratchpad): 4 class figures, merged one on the next page;
  profile type / user classes and presets; Green interval 15 s–5 min; battery rule only when not plugged in; default 5
  pre-loads; switch-trained model (670 switches, 8 apps, top-1 71.2 / top-3 85.9 / top-5 91.0, baseline 36.7);
  chart_closed; user_profile table; learned.json; installer folder instead of C:\ZARI; 4.5 now 46 UI figures
  (all onboarding steps incl. profile type, Engine learned, Account & security, Permissions wizard / needed, extra parts of
  dashboard, RAM, logs, inference, scheduler, Green, profile, settings b–e); functional tests updated to the 11 Dec shots;
  test counts 236; live hit rate reported honestly (PER-3 / BO-1 not met on 11 Dec).
- Built: python build_report.py -> finalize.ps1 (Word COM: TOC/LoF/LoT, PDF). 155 pages (was 134), no blank pages,
  no broken references. Class diagrams pp. 46–48, merged p. 49.
- Replaced `.dev/rough/thesis/doc/complete document/ZARI Final Report.docx/.pdf`; old 6 Dec versions moved to
  `complete document/archive-2026-12-06/`.

## Outcome
Report updated with every screen and corrected diagrams. Live hit rate 36.4% (48/132, 7 days to 11 Dec) vs 75.6% on 2 Dec:
the report states the 60% target is not met at the time of writing.

## Follow-ups
- `ZARI Final Report_merged.pdf` (6 Dec, report + extra pages) was NOT rebuilt; it still holds the old report.
- Windows toast not captured (PrintWindow cannot grab it).
- Location permission switch is not wired to any setting.
- PermissionsWizardScreen (/permissions) is unreachable from the normal flow.
- App fixes not committed; exe/ZARI-Setup.exe rebuilt with them on 11 Dec (see tooling/2026-12-11-rebuild-installer.md).
- build\windows\x64\runner\Release was rebuilt as the normal app on 11 Dec.
- Hand edits in Word since this build must be diffed before the next regeneration.
