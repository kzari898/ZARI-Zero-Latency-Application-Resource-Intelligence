---
title: Closed app: warm at once only at 85%+, else after 30 min; is the prediction right / per the doc?
status: done
created: 2026-12-01
updated: 2026-12-01
area: backend
---
## Request
1. "App closed by user: if prediction confidence > 85% it should be warmed, otherwise notification after half an hour." User chose: 85%+ -> warm at once, toast still 30 min after close; under 85% -> nothing for 30 min, then warm + toast.
2. "Every user uses apps differently on different days; today (Tuesday) I did not use Android Studio last week on this day. Is the prediction / the way of prediction correct, and is it the way the doc says?"

## Actions
- Before: closed apps hidden 10 min (RecentlyOpen.Grace), warmed from 10 min, toast at 30 min (NotifyPolicy.Due).
- ZariBackend/PreloadPlanner.cs: RecentlyOpen.Grace = NotifyPolicy.Gap (30 min). Plan(..., recentlyClosed): a recently closed app (not open now) is added to the excluded set unless its ranked P >= settings.NotifyConfidence (85%); ranking recomputed. Toast rule unchanged (still 30 min after close).
- ZariBackend/Program.cs: Plan gets openApps as open + `recentlyClosed: excluded`; comments 10 -> 30 min.
- Tests (RecentlyOpenAndNotifyTests): 30-min window; under 85% hidden at 2 and 29 min, back at 31; 85%+ picked at 2 min. dotnet test 99/99; engine build -warnaserror 0 warnings.
- lib/services/chatbot/chatbot_response_service.dart: "why predicted" + "preload rule" texts (EN / Roman Urdu / Urdu) updated from the 10-minute rule. flutter analyze (chatbot) clean; assistant_language_test passed.
- Release rebuilt (53.9 MB, app.so 18:06); engine deployed (old -> ZariBackend.prev.exe, new pid 7984 at 18:07:17, hash = release). Log right after: toast android studio 77%, then "launched android studio: HIT".
- Analysis (scratchpad studio_usage.py, uses auto_retrain_service.load_switch_events on Documents\ZARI_Data\zari.db): 599 switch rows 1 Nov - 1 Dec. Tuesdays: 5 days, 31 switches total; 24 Nov had 2 Android Studio switches of 14. Android Studio share: Sat 15%, Sun 16%, Thu 2%, Tue 6.5%. Next app after Edge 15:00-18:59: Android Studio 27% (all data, n=26), 33% (last 7 days, n=6).
- Doc (.dev/rough/thesis/doc/extracted_document_content.md): Random Forest on context/usage patterns (FE-2, line 369), LI-2 preload only at > 85%, FR9.2/Table: > 80%.

## Outcome
- Rule live and in windows-release/ZARI-windows.zip.
- Answer: method matches the doc (local RF on time/day/context + previous app; NN as verifier is extra). Android Studio after Edge in the afternoon is the most common pattern in the data, so the pick is reasonable, but the shown 55-77% is higher than the real ~30% (probabilities renormalised after removing open apps; RF not calibrated; very little data per weekday, so day-of-week has little effect). Code warms from 10% (doc: > 85%); 85% is used for heavy-app pre-launch and immediate toasts.

## Follow-ups
- Engine restart forgets close times (in memory): first 30-min window after a restart is not enforced.
- The 2 Android Studio switches on 24 Nov may be the self-restoring pre-launch bug fixed today (not verifiable from data).
- Possible: calibrate / show un-renormalised probability; doc vs code 10% warm floor (decide which to change).
- Not committed.
