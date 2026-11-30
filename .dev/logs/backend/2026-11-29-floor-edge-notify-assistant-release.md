---
title: 10% preload floor, Edge fix, 30-min notifications, multilingual assistant, release + desktop icon
status: done
created: 2026-11-29
updated: 2026-11-29
area: backend
---
## Request
"run it and set the assistant also its functions and everything it cant just ans for a few questions and when asked in another language or in different words its unable to answer also i need you to check sometime the edge is open and it give the predictions of edge also when i closed edge it directly give its predictions for edge every predictions notification must be given in half an hour but if the app has a threshold above 85% it should skip the wait of half an hour also if it is possible create icon of the zari on desktop that if i tap on it it opens the app which is linked with the window release the fresh window release should be shown"

## Actions
Preload floor (replay, read-only):
- Scratch script replayed the installed forest (C:\Users\kzari\OneDrive\Documents\ZARI_Data\models\zari_forest.json) on 249 snapshots newer than its trained_at (2026-11-24 22:13), using scripts/auto_retrain_service.py loaders.
- Picks scored 5-10%: 70, opened 0. Hit rate 63.1% at 5%, 10% and 15% floors; avg apps preloaded with 3 slots 1.96 (5%) -> 1.67 (10%) -> 1.35 (15%). Sample small, so 10% chosen.
- Set ZariBackend/PreloadPlanner.cs NoiseFloor 0.05 -> 0.10 and lib/screens/inference/feature_inference_screen.dart preloadNoiseFloor 0.10. ZariBackend.Tests/PreloadPlannerTests.cs floor test updated.

Edge:
- zariengine.log (C:\ZARI): since the 2026-11-28 17:26 session the engine never predicted Edge on a tick that listed Edge as open; Edge predictions came on ticks whose open list lacked Edge (114 of the last 2000 status lines had an empty app list, e.g. at boot). Closing Edge made it the top pick at once (most-used app).
- New RecentlyOpen (PreloadPlanner.cs): apps open now or seen open in the last 10 min are excluded from planning, shadow picks and the shown ranking (Program.cs). Launch hit/miss scoring still uses the real open list.

Notifications:
- New NotifyPolicy (PreloadPlanner.cs, linked into tests): at most one "ready" toast per 30 min; an app >= the confidence bar (min_confidence, 85%) skips the wait, once per app per 30 min; only freshly warmed apps count. ZARIActionEngine.NotifyReady uses it and tracks the last toast. Before: toasts only at >= 85%, per-app 30 min.
- Settings wording for "Notification confidence" and "Inference notifications" updated.
- Tests: ZariBackend.Tests/RecentlyOpenAndNotifyTests.cs (6).

Assistant (lib/services/chatbot/):
- chat_intent_service.dart rewritten: weighted cue words per topic in English, Roman Urdu, Urdu script and Hindi; word/phrase/prefix matching (Unicode letters + marks); command parsers first (feedback, schedules incl. "se ... tak", green on/off, remove schedule, open app). Language detection (Urdu script / Roman markers / Devanagari).
- New topics: nextApp, preloadStatus, preloadRule, notifications, zombies, openApp (launches via actionEngine), greeting, thanks, help. models/chat_intent.dart: new enum values + ChatLang + ParsedIntent.lang.
- chatbot_response_service.dart: replies in the user's language for new topics, model status, help/fallback; model status shows test accuracy at the user's preload count (= Settings), first-guess accuracy and the engine's live 7-day hit rate, named apart; removed the wrong "85% threshold" texts.
- chatbot_service.dart welcome message lists languages. Tests: test/assistant_language_test.dart (3; 30+ phrasings).

Release + deploy:
- scripts/build_windows_release.ps1 run (via powershell.exe; running it with 2>&1 inside PS 5.1 made Flutter's NuGet notice fatal). windows-release/ZARI-windows.zip 53.9 MB; app/data/app.so dated 2026-11-29 03:56.
- Engine deployed: C:\ZARI\ZariBackend.exe renamed to ZariBackend.prev.exe (older prev deleted), new exe copied, old process stopped, new started (pid 18220, session 13:54:27). Log shows predictions and a HIT; Edge open -> spotify predicted. "[Maintenance] removed 691 outdated rows" at start is the existing daily cleanup (seen in earlier sessions).
- Desktop shortcut C:\Users\kzari\OneDrive\Desktop\ZARI.lnk -> windows-release\ZARI\app\code.exe (icon from the exe). The release script rebuilds that folder in place, so the shortcut always opens the latest release.
- Closed the ZARI test window launched earlier (pid 3544) before building.

Checks: dotnet test 84 passed (before notify tests were added: then all incl. new ones passed); flutter test 94 passed; flutter analyze clean.

## Outcome
Done. Not committed (no push requested).

## Follow-ups
- Online AI answers (any question) would need an API key; offline assistant covers ZARI topics only.
- Older assistant handlers (schedule confirmations, history table, green mode details) still reply in English.
- In-app fallback predictor (used only when the engine is down) does not have the 10-minute rule.
- Not run: the installer (would re-point the logon task); the shortcut opens the release folder directly.
