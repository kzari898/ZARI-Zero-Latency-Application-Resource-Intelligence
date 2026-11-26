---
title: Layout redesign, taste-skill look, real app icons, RAM section
status: done
created: 2026-11-27
updated: 2026-11-27
area: frontend
---
## Request
1. "Redesign all the layouts, make sure the screen is not clamped, use professional UI practices, make the user experience easier, intellectual and interesting."
2. Mid-task: "use vector illustrations wherever possible."

## Actions
Diagnosis (before screenshot at 1100x760): 7 metric tiles in one row overflowed (red overflow stripes, labels cut to "RA…"); the cloud-sync banner was drawn over the page header; most pages were `Padding > Column > Expanded(list)` pinned to the window height, so lists and side panels were squeezed or overflowed on short windows.

New shared layout - `lib/widgets/page_layout.dart`:
- `PageHeader`: eyebrow (sidebar section), title, live one-line subtitle, optional badge, actions in a Wrap that drop under the title below 820 px.
- `PageScaffold`: the whole page scrolls (CustomScrollView); sections stagger in once (Entrance); long lists passed as slivers are built lazily. Gutter grows with window: 24 / 32 / 44.
- `SplitRow`: side by side above a breakpoint, stacked below; natural heights.
- `AutoGrid`: as many columns as fit, balanced (7 tiles -> 4 + 3, never 6 + 1); tiles in a row share height.
- `SliverCard`: card surface around slivers (RAM process table).

Screens moved onto it: dashboard, RAM manager, zombie detector, safety, logs, inference, scheduler, green mode, profile, settings, account & security, assistant (header + gutter; chat keeps its fill-height layout).
- Dashboard: subtitle is a live summary ("Next likely app: spotify (68%) · 2 of 2 preloads ready · RAM 52% used"); ML prediction card now prefers the live engine prediction (it showed "---" while the engine was predicting); engine "last update" shows "5 h ago" instead of a raw ISO timestamp; activity feed no longer a fixed-height ListView; fixed 600 px block removed.
- Settings: "On this page" index on the right above 1100 px, jumps to each section (GlobalKey per section title).
- Logs: search takes a full row on narrow pages so filter chips stay together; buttons sentence case (Filled/Outlined).
- Assistant: six starter-question chips (each matches an existing intent) until the first message.
- Shell: banners sit above the page and push it down (were Positioned over it). Ctrl+1..9 open the first nine pages (HardwareKeyboard handler on physical digit keys; tooltip shows the shortcut).
- Sentence case for leftover uppercase labels touched on the way (buttons, empty-state titles, green mode, safety status).
- Fixed mojibake in feature_inference_screen.dart ("51.0Â°C", "â€“", "â†’" and the comment rules).

Vector illustrations - `lib/widgets/illustrations.dart` (added `flutter_svg`):
- 9 SVGs with colour tokens filled from the theme at build time (light/dark, optional status accent): logs, allClear, calendar, search, predict, chart, lock, lost, offline.
- Used in: logs empty + error, zombie all-clear, scheduler empty, RAM "no processes match", inference idle, accuracy chart empty, permissions explanation + wizard, 404 page (rewritten; it had a hard-coded black background), offline info dialog.

Tests: `test/layout_and_illustrations_test.dart` (3): every SVG has all tokens filled in both themes, every illustration renders, AutoGrid column balancing.

Checks: `flutter analyze` clean; `flutter test` 92 passed; `flutter build windows --release` OK. Screenshots at 1100x760 and 1900x1060 (dark), light-mode zombie + dashboard; illustrations rendered to a golden in both themes (temporary test, deleted). Theme restored to dark (the setting found on launch).

## Outcome
Done. Not committed (no push requested).

## Follow-ups
- Auth split screens, profile onboarding and the permissions wizard's internal layout were not restructured (they already centre in a scroll view); only the illustrations reached the wizard.
- Card-level uppercase eyebrow titles (e.g. "BACKGROUND ENGINE") kept as the existing design.
- The illustration previews used the default seed colour; in-app they take the app's cobalt primary.

## Round 2 (same day)
Request: "there is no change at all, use dribbble, taste skill to redesign the layout, and the illustrations you added were useless." Then: "fix ram section its simple."

Actions:
- taste-skill loaded. Its HTML gate/kit does not apply to a Flutter app; its `start.mjs` crashes on Node 24 (imports a CommonJS file as ESM). Ran a patched copy in the scratchpad (kit files untouched) for the deal: palette "Candy on black" (#000 / #0d0d0d / aqua #93F1F7), type Urbanist + DM Mono. `.taste-skill/` (history + gate state) was created in the project root by the deal.
- Theme: dark = dealt palette (true black, aqua primary, black text on aqua); light = paper + teal #0B8C96. Urbanist everywhere, DM Mono for small figures; radius 12/16/22. Bluish charcoal literals in 24 files mapped to neutral black. Token neonViolet -> teal, neonCyan -> blue.
- Illustrations deleted (lib/widgets/illustrations.dart, flutter_svg removed); empty states use a small `EmptyMark` icon tile.
- Real app icons (taste rule 7): `lib/services/app_icon_service.dart` resolves label/process -> exe via ZARI_Data/app_paths.json, extracts the shell icon (IShellItemImageFactory, 96 px, alpha; Store apps work) to %LOCALAPPDATA%/ZARI/icons, batched in one PowerShell run; `lib/widgets/app_icon.dart` (`AppIcon`, monogram fallback; `EmptyMark`). Used in: dashboard hero + "Also likely" + Ready in RAM, sidebar Up next, RAM process rows + preload shelf + memory map legend, inference prediction + ranking, logs app chips, pinned/blocked chips, zombie cards + "Watching N apps".
- Shell v5: floating rounded sidebar with a live "Up next" card (hidden on the dashboard); top bar with Ctrl+K search (command palette: pages with Ctrl+N hints, green mode, theme, account), RAM / CPU temp / engine chips, profile avatar; rounded banners under the top bar.
- Dashboard bento: "Up next" hero (real icon 56 px, 40 px name, confidence, runners-up, live pipeline flow) beside Memory (compact gauge) + Ready in RAM; KPI grid (time saved, hit rate, accuracy, processes, zombies); RAM chart + activity; pinned/blocked; accuracy chart. Removed the old engine card, ML badge and engine pill (now in the top bar).
- Card headings to sentence case (shared `sentenceCase`, settings/profile/app list titles, 10 literal labels).
- RAM section: "Memory map" (used GB large, one bar split by the top 5 apps + system/other, legend with real icons and GB) beside "At a glance" tiles (in use %, processes, preloaded = engine warm count, zombies); each process row has a memory bar scaled to the biggest process; sizes shown in GB above 1 GB.

Checks: flutter analyze clean; flutter test 90 passed (2 illustration tests removed with the file); release build OK. Screenshots at 1900x1060: dashboard, RAM manager, inference, zombie, command palette.

Incident: while screenshotting, SendKeys typed "theme" + Enter; a capture showed a 199x34 window, so the keys may have gone to another window. GUI automation stopped there; later checks sent one Ctrl+2 only after confirming ZARI was the foreground window.

Follow-ups:
- "vs code" in ZARI_Data/app_paths.json points to ZARI's own build (both executables are named code.exe), so preloading "VS Code" could launch ZARI. Fix: rename the Flutter binary (BINARY_NAME in windows/CMakeLists.txt) and update the installer.
- Light mode of round 2 not screenshotted.
- `.taste-skill/` in the project root: add to .gitignore or delete.
