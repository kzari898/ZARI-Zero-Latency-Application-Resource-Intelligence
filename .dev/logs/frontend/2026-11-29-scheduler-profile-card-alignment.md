---
title: Scheduler + Profile card alignment
status: done
created: 2026-11-29
updated: 2026-11-29
area: frontend
---
## Request
"The card spacing in cards in schedule and profile is not aligned. Adjust the layout."

## Actions
- `lib/screens/scheduler/scheduler_screen.dart`
  - Composer | Quiet windows `SplitRow` is now `equalHeight: true`, so both cards end on the same line (the clock card was much taller than the rule list).
  - `_MiniBar` is a flex `Row` instead of a `LayoutBuilder` + `Stack`, because `IntrinsicHeight` cannot measure a `LayoutBuilder`.
- `lib/screens/profile/profile_screen.dart`
  - The right column holds only Numbers + Green mode. The Account and This-build spec sheets moved to their own equal-height row under both columns, so the two columns come out about the same height.
  - "What ZARI does for you" now sits inside a `GlassCard`, so its title starts on the same line as "Your day". The toggle tiles use `kTilePadding` (16) and `minTileWidth` is 170.
  - Numbers rows lost their 4 px horizontal inset, so the labels line up with the card title.
  - Banner actions Wrap centres its children vertically, so "Edit profile" and "Sign out" sit on one line.
- Checks: a temporary off-screen render test (dark theme, 1400 and 900 wide, fake providers, no real DB) passed with no layout exceptions, and the screenshots were inspected. The test and its PNGs were then deleted. `flutter analyze` on both screens: clean. `flutter test`: 96 passed.

## Outcome
Done. Not committed.

## Follow-ups
- Profile's top row is balanced, not equal-height. Equal height would mean removing the `LayoutBuilder`s in `_DayCard` and `AutoGrid`. Its Numbers card height was estimated, because the render test cannot load the summary (private provider + DB).
- Light theme and real fonts were not checked (the render used test fonts).
