---
title: Complete the FYP final report on the FA-25 template (+ revisions 2–3)
status: done
created: 2026-12-02
updated: 2026-12-02
area: docs
---
## Request
Complete the report in .dev/rough/thesis/doc using the "Final Report Template_FA_25" strictly (headings, styles, sizes, text), fix earlier mistakes, correct the technical writing, include diagrams, match every number to the project/code, and save it in a "complete document" folder next to the two PDFs. Mid-task: user asked for fresh screenshots of the current app (no reuse of old ones); the app was already signed out for the auth screens.

## Actions
- Read: template PDF (fonts/sizes via PyMuPDF: TNR; chapter 16 bold, H2 14, H3 13, body 12, captions 9 bold, front titles 24/29), report PDF (SDS + 3) and the newer SDS + 60% PDF, the 2026-11-13 review generator (make_pdf_review_docx.py) and its log.
- Checked code facts: ResourceSafetyGuard (20% / 75 °C / CPU load 85% / RAM 80%), PreloadPlanner (3 slots, smart 10% / strict 85%, verifier slot, 30-min notify), AppWarmer (512 MB, IDE 3 GB, 1.5 GB free), HeavyAppPrelauncher (85%, 6 GB, 10 min), ModelHealth (200 / 30 / 0.10), FeatureVector (14), GreenModeManager (3 s / 15 s), auto_retrain_service.py (RF 200/15/5/sqrt, NN 12-128-64-32-n, 7-day test, half-life 7 d, min 200 rows), Program.cs retrain triggers (weekly, 500 snapshots, uninstall, 6 h), profile backup (PBKDF2 150k, AES-256-GCM), firebase merge rule, rules files, DB schemas, model_comparison README.
- Live data (read-only): training_status.json (6,608 rows, 12 classes, top-1 41.9%, top-3 63.0%, baseline 45.5%, install 65.3% vs 62.5%), engine_status.json (hit rate 93/123 = 75.6%, forest 100/134, network 88/134, CPU 0.37%), zari.db (11,402 snapshots, 28 Aug – 2 Dec 2026), launch_bench.json.
- Ran tests: dotnet test 101/101, flutter test 101 passed, python unittest 14 OK.
- Screenshots: launched windows-release/ZARI/app/code.exe, captured 11 sidebar screens + scrolled views, then (signed out) Welcome, Sign in, sign-in validation, Forgot password, Create account, create-account validation (client-side only, nothing submitted). Email masked on the Profile shot. VS Code window was resized by mistake and restored (maximised). App left on the Sign-in screen for the user to log in.
- Redrew 25 figures from code as SVG→PNG (use case ×2, conceptual + layered architecture, context, 8 activity, 3 class, 6 sequence, 3 state) + 3 charts.
- Generated the report with python-docx; Word COM updated TOC / List of Figures / List of Tables and exported PDF.
- Created: .dev/rough/thesis/doc/complete document/ZARI Final Report.docx and .pdf (105 pages).
- Created: .dev/rough/thesis/build_complete_report/ (build scripts, figures, screenshots, mockup images) to regenerate.

## Outcome
Report follows the template: title page, second title page, Declaration, Certificate of Approval, Executive Summary, Abstract (template sentence structure), Acknowledgement, Abbreviations, TOC, List of Figures, List of Tables, Chapters 1–8, Appendices A–E. Roman front-matter numbering, arabic from Chapter 1.
Corrections vs the old PDF: 40 °C → 75 °C; invented 88.5% / 50,000-row metrics → real metrics; RF is the deployed model (not only a benchmark); file-cache warming instead of "suspended processes"; reset link instead of OTP; real references instead of the four unverifiable citations; real DB schema (no password column); no Android/macOS; renumbered FRs (FR12.x for backend); "Scope Document" header removed; abbreviations table re-aligned; real email/password removed from tests; test results only where observed or covered by an automated test (CPU-load rule marked "Not tested").

## Follow-ups
- Not done by me: Permission wizard and profile-setup screenshots (only appear after registering a new account) – capture if the supervisor wants them.
- Chapter 8: attach the Turnitin report.
- Certificate page: co-supervisor line from the template omitted (none known) – add if there is one.
- Mockups M1–M11 are the old design images (kept as mockups, labelled as initial designs).
- App inconsistencies seen in the screenshots (not changed, not asked): Profile "Model accuracy 89.0%" vs 63.0%/75.6% elsewhere; Settings says "12 Context Features" for the forest (it uses 14); dashboard still has a "7-Minute Launch Verification" chart (91%) next to the launch-based hit-rate tile.
- No confusion matrix / per-class precision-recall in the pipeline (stated in 4.2 and Future Work).

## Revision 2 (2026-12-02): figure pages, B&W diagrams, events, algorithms, tests, onboarding shots
### Request
Every diagram and screenshot on its own page; remove the frame tag in the diagrams' upper corner; diagrams black and white; reserved pages for screens without screenshots; update TOC; re-check the event–response table; add algorithms; add 2 cases to every testing table. Mid-task the user pasted 9 onboarding screenshots into "complete document" to be placed with headings and captions.
### Actions
- build/diag.py: diagram frame tag no longer drawn; `_mono()` turns every non-grey colour into white fill / black ink (self-check assert). diagrams.py: charts use black / white / grey bars. All 28 figures regenerated; scripted check found no coloured pixels.
- build/rlib.py: `fig()` starts each figure on a new page (only headings directly above may share it) and caps picture height; `save()` starts whatever follows a caption on a new page.
- build_report.py: descriptions of activity, sequence, class, state diagrams, charts and UI screens moved into text/lists before the figures; Event–Response table grew from 10 to 22 events (boot, snapshot timer, lock, settings reload, quiet window, Green Mode, pre-load done, idle IDE end, gaming, retrain due, daily maintenance, location timer) checked against Program.cs, ContextAwarenessService, BackgroundDataCollector, LocalDataManager.Maintain, HeavyAppPrelauncher; FR12.9–FR12.12 added; 6 algorithms added (BuildFeatureVector, QuietWindowBlocks, FileCacheWarming, HeavyAppPrelaunch, ModelMerge, ProfileBackupEncryption) from the code; every unit/functional/integration table +2 real cases, BR1 +2 boundary cases, test-case tables added for BR2 and BR3; placeholders (dashed frame) for Email Verification, Permissions Explanation, Account Security, Windows notification.
- User screenshots copied (originals left in place) to build_complete_report/shots/26_onb_name … 34_onb_done and placed as 4.5.x Profile Setup (4 steps), Permission 1–4, Setup Complete; FE-4/FE-5/FR1.4 text aligned with what they show.
- Repo: test/safety_rule_test.dart +1 test (75 °C / 20% boundaries) so the new safety cases are real; `flutter test` on it and prediction_schedule_test: all passed. Flutter count 101 → 102 in the report.
- Rebuilt docx, finalize.ps1 (Word COM) refreshed TOC/LoF/LoT and exported PDF: 160 pages, 73 figure pages, none with extra text, no blank pages.
### Follow-ups
- Replace the 4 placeholder pages with real screenshots (Email Verification, Permissions Explanation, Account Security, Windows toast).
- Mockup images M1–M11 are still in colour (they are UI designs, not diagrams).
- The 9 pasted screenshots are still in "complete document"; delete them there if not wanted.
- CPU-load safety rule (R4) still has no automated test.

## Revision 3 (2026-12-02): page layout per figure, placeholders removed, chapter titles
### Request
Mockup and its requirement table on one page; every diagram and screenshot page ordered topic → figure → caption → description; remove the screenshot placeholders (keep the welcome screen); check chapter numbering.
### Actions
- build/rlib.py `fig()`: new `topic`, `desc`, `keep_next`, `max_h` arguments; picture height sized so heading/topic + figure + caption + description fit one page; content after the description starts a new page (mockups keep their table).
- build_report.py: every diagram (use case, architecture, activity, class, sequence, state, charts, context) has a bold topic line and its description under the caption; UI screenshots: heading → screenshot → caption → description; mockups capped at 3.6 in so image + caption + FR table share the page; 2.5.12 starts on a new page; the 4 placeholder pages and their generator removed (Welcome and Setup Complete screens kept); chapter headings changed from "1 Chapter 1: …" to "Chapter 1: …" (as in the template TOC); use-case descriptions list the exact use cases drawn in diagrams.py.
- Rebuilt + finalize.ps1: 138 pages, 69 figure pages each with exactly one figure and one caption, all 11 mockups on the same page as their table, no blank pages; TOC/LoF/LoT refreshed.
### Follow-ups
- Email Verification, Permissions Explanation, Account Security and the Windows toast have no screenshot in the report now (placeholders removed on request).
