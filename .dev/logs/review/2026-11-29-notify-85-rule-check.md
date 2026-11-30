---
title: Check the 85% / 30-minute notification rule
status: done
created: 2026-11-29
updated: 2026-11-30
area: review
---
## Request
"If an app's confidence is above 85%, warm it and notify at once; apps under 85% are preloaded and notified with a 30-minute gap. Is this done? Check and tell me."

## Actions
- Read `ZariBackend/PreloadPlanner.cs` (`NotifyPolicy`, `PreloadSettings.NotifyConfidence` = 0.85) and `ZariBackend/ZARIActionEngine.cs` (`ExecutePreloads`, `NotifyReady`).
- Read the earlier log `logs/backend/2026-11-29-floor-edge-notify-assistant-release.md`.
- Ran `dotnet test ZariBackend.Tests --filter RecentlyOpenAndNotify`: 6 passed.
- Running engine `C:\ZARI\ZariBackend.exe` was built 19:01 (pid 16640, started 19:27). It is newer than the last source change (18:19), so it runs this rule.

## Outcome
Done and live:
- Warming: every pick at or above the 10% floor, up to the preload count, is warmed, whatever its confidence.
- An app at >= 85% that was freshly warmed: a toast right away, skipping the 30-min wait. Limited to once per app per 30 min.
- Under 85%: a toast only if 30 min have passed since the last toast.
- Notes: >= (exactly 85% counts). One shared 30-min clock (an 85%+ toast also restarts the wait for the others). The toast lists every ready app. Already-warm apps do not trigger a toast. No toast during gaming snooze or with notifications off. 85% follows the Settings "Notification confidence" value.

Follow-up question: "the first time, an 85%+ app that is not open is notified at once; after the app is closed and 30 min pass, notify again. Is that right?"
- Also read `AppWarmer.cs` (`RewarmAfter` 10 min, "already warm") and `RecentlyOpen.Grace` (10 min).
- First part: yes.
- Second part: not exactly. The per-app 30 min is counted from that app's last toast, not from when it was closed. After closing, the app is ignored for 10 min (RecentlyOpen). It can then be toasted as soon as 30 min have passed since its last toast. Also, an 85%+ app that is never opened is re-warmed every 10 min and toasted again every 30 min.

Change (user: "the next notification for that app comes only after 30 minutes have passed since you closed it"):
- `ZariBackend/PreloadPlanner.cs` `NotifyPolicy`: new `Due(app)`. An app is only eligible once 30 min have passed since its last toast OR since it was last seen open. This applies to every app (85%+ still skips the shared 30-min gap).
- `ZariBackend/ZARIActionEngine.cs`: new `NoteOpen(openNow)` stamps `_notified[app]` every tick while the app is open. `NotifyReady` leaves apps that are not yet due out of the toast list.
- `ZariBackend/Program.cs`: calls `action.NoteOpen(openApps)` after `recentOpen.Update`. Open apps include tray/background processes.
- Wording: Settings "Inference Notifications" subtitle, and the assistant's notifications answer (EN, Roman Urdu, Urdu).
- Tests: 2 new in `ZariBackend.Tests/RecentlyOpenAndNotifyTests.cs`. `dotnet test` 91 passed. `flutter analyze` (settings, chatbot) clean. `assistant_language_test` passed.
- Deploy: `dotnet publish` (exe 23:10:57). Old pid 16640 stopped. `C:\ZARI\ZariBackend.exe` renamed to `.prev.exe` (older prev deleted), new exe copied, started via the Startup `ZARI_Collector.lnk` (pid 17560, session 23:11:20). One engine running, and the log shows normal predictions. "[Maintenance] removed 2732 outdated rows" is the existing startup cleanup.
- The Flutter text changes are not in the Windows release build yet (not rebuilt). Not committed.

Release rebuild (user: "rebuild it; does the desktop icon show the new version?"):
- No ZARI app was running. Desktop `ZARI.lnk` points to `windows-release\ZARI\app\code.exe`.
- `scripts/build_windows_release.ps1` (run via powershell.exe): OK, `windows-release/ZARI-windows.zip` is 53.9 MB.
- `app\data\app.so` is dated 23:55:45 and contains the new Settings text. `code.exe` keeps its 2026-11-27 date: the runner is unchanged and the Dart code lives in `app.so`.
- The engine was not redeployed again (it already had the change from 23:11).

Question 2026-11-30 ("under 85%, nothing is loaded and no toast after 30 min, right?"):
- Re-read `NotifyPolicy` in `PreloadPlanner.cs`. Answer: no. Picks from 10% up are still warmed, and they are still announced once the 30-minute gap is up. 85% only skips that wait. No code change.

## Follow-ups
- None.
