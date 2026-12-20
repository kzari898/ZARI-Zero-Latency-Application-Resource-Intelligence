---
title: No notifications for two days: cause and project health check
status: done
created: 2026-12-13
updated: 2026-12-13
area: review
---
## Request
"check all project is it working almost from the last two days i havent received a single notification y?"

## Actions
- Read (no edits to code): installed engine log %LOCALAPPDATA%\Programs\ZARI\engine\zariengine.log, Documents\ZARI_Data\
  engine_status.json + zari_settings.json, ZariBackend ZARIActionEngine.cs (NotifyReady, gaming snooze, IsGameProcess),
  PreloadPlanner.cs (NotifyPolicy, PreloadSettings), ToastLauncher.cs, Program.cs main loop, lib/models/user_class.dart.
- Checked Windows: AUMID "Z.A.R.I." registered, notifier Setting = Enabled, last toast added 13 Dec 23:38:47,
  10 ZARI toasts in Action Center. Sent one test toast as Z.A.R.I.
- Log analysis per engine session (10–13 Dec): toasts, blocked ticks, highest prediction.
- dotnet test ZariBackend.Tests: 111/111 pass. flutter test: 108 pass.

## Outcome
- Engine running (pid 1724 since 13 Dec 15:34), status healthy, no game detected, safety OK.
- 10 Dec 04:48 → 13 Dec 18:34: only 2 toasts (Spotify 89%, Edge 85%). Every other tick's top prediction was under 85%
  (max 78.8%) and got no toast. 13 Dec 15:35–18:34 VS Code was picked at 36–54% for 3 h with no toast.
- 13 Dec 18:34:40 zari_settings.json was rewritten (now prediction_mode "smart", min_chance 0.10); 40 s later toasts
  restarted and fired every 30 min at 36–68%.
- Conclusion: an "85%+ only" setting was in force (Strict prediction mode, which is the Gamer class preset, or a
  Minimum chance near 85%); it was switched back at 18:34 today. Not a code bug; toasts reach Windows.
- Also: Saturday schedule (day 6, 08:20–20:30) blocked all predictions on 12 Dec 12:47–20:29 (898 blocked ticks).
- Which of the two settings it was cannot be told from the log (old settings value not kept).

## Follow-ups
- If today's toasts were not seen as pop-ups, check Windows Do Not Disturb / Focus (they are in the notification centre).
- This PC still runs the 10 Dec install; exe/ZARI-Setup.exe (11 Dec) not installed.
- Possible: log the settings the engine loads on each change, so the next "no notification" question is answerable.
