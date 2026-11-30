---
title: Scheduler + Green Mode redesign, spacing pass on every screen, overnight schedule fix
status: done
created: 2026-11-29
updated: 2026-11-29
area: frontend
---
## Request
The pending pasted note from the field-guide session: redesign Scheduler and Green Mode and fix spacing and alignment on every screen. Picked up with "continue where you stopped".

## Actions
Spacing pass. The earlier part of this session left no log, but the tree shows it:
- `lib/widgets/page_layout.dart`: spacing tokens `kCardPadding` (24), `kTilePadding` (16), `kControlHeight` (40). Header actions get one shared height, `SplitRow.equalHeight`, and new `Stacked`.
- `glass_card.dart` default padding and `metric_tile.dart` padding now use the tokens. `app_theme.dart` TextButton is compact. Dashboard, chat and the inference/safety/profile pages use the tokens.
- `ram_manager_screen.dart`: sorts a copy of the list (sorting the provider's const list threw).
- This part: Settings header gap 26 → 24 and first card gap 16 → `kSectionGap`. In Logs, the search box and filter chips are both `kControlHeight`. Zombie banner and cards use card padding.

Scheduler (`lib/screens/scheduler/scheduler_screen.dart`, UI rewritten; add/validate/clock-style logic kept):
- Week board: 7 day rows on a 24 h scale with a 3 h grid, a now line on today and a legend (on / off / new). The window being composed shows as a cyan preview. Tap a day to select it. Overnight windows are drawn as two pieces (tonight + next morning).
- Composer: live clock + style picker, 7 equal day segments, From → To time tiles, a duration line ("runs past midnight into Monday"), add button, safety note.
- Rules: sorted list with day badge, mono time range, 24 h mini bar, duration, Material Switch, and a delete button that is always visible with a tooltip (it used to fade in on hover only).

Green Mode (`lib/screens/green_mode/green_mode_screen.dart`, rewritten):
- Hero: verdict text and a large switch (bloom kept). A "one minute of checks" tape shows Standard as 20 dots (3 s) and Green as 4 dots (15 s).
- "What changes" table, Standard vs Green: check interval, checks per hour, preloading (paused in green: ZARIActionEngine skips preloads), screen updates, safety. "Right now" chips below it.
- "Your green time": a daily 60-min goal ring, total green time, engine checks skipped (16 per green minute), and the 4 badges as a milestone track.
- Removed: the made-up CO₂ figure, the emoji (they rendered as empty boxes), the RAM card (not about green mode), and claims I could not confirm in the code ("slows animations", "limits RAM scanning").

Bug fix: overnight schedules (for example 22:00–07:00):
- The engine (`ScheduleRule.Blocks` in `ZariBackend/PreloadPlanner.cs`) never blocked them, because start > end could never match. The app (`PredictionSchedule.isActiveNow`) counted the early-morning part on the same weekday. Both now use one rule: from the start on the rule's day to the end on the next day.
- `prediction_schedule.dart` gains `startMinutes`, `endMinutes`, `crossesMidnight` and `durationMinutes`.
- Tests: `ZariBackend.Tests/SettingsAndProbesTests.cs` (5 overnight cases) and `test/prediction_schedule_test.dart` (2).

Checks: `flutter analyze` clean. `flutter test` 94 + 2 new passed. `dotnet test` 89 passed. Rendered off-screen (temporary test, dark theme, 1280 and 860 wide, green on and off): no overflows. The temporary render test and its PNGs were deleted.

Release + deploy (after the user said "rebuild done"; the running engine was still the 04:01 build, and the user had only a debug app open):
- `scripts/build_windows_release.ps1` OK: `windows-release/ZARI-windows.zip` 53.9 MB, engine published 19:01.
- Engine process 14620 (started from Explorer) stopped. `C:\ZARI\ZariBackend.exe` renamed to `ZariBackend.prev.exe` (the older prev was deleted), the new exe copied in and started (pid 16640, session 19:27:08). Its first log line is a normal prediction; no errors.
- Logon task `ZariIntelligenceEngine` is disabled and points to the old `D:\ZariEngine`. It was left as it is.

## Outcome
Done and deployed. Not committed and not pushed.

- Correction (later the same day): the engine does start at sign-in. The Startup folder has `ZARI_Collector.lnk` (launches `C:\ZARI\ZariBackend.exe`) and `ZARI_Watchdog.vbs` (running, pid 15720), which restarts the engine within 3 minutes if it stops or its heartbeat is over 8 minutes old. After the swap there is still exactly one engine (pid 16640).

## Follow-ups
- The disabled `ZariIntelligenceEngine` task (pointing to `D:\ZariEngine`) is a harmless leftover. Delete it only if the user asks.
- Light theme and real fonts not checked (the off-screen render used system fonts).
- `validate()` does not check overlaps between an overnight window and the next day's windows.
