---
title: Full re-check; Android Studio 96% no toast; chatbot accuracy
status: done
created: 2026-11-30
updated: 2026-11-30
area: review
---
## Request
"Check everything again, it should work with no mistake; can we make the chatbot more efficient, if yes do it." Mid-task: "Android Studio shows 96% but no notification, why?" then "it opened but still check it".

## Actions
- Re-read today's changes (HeavyAppPrelauncher, settings _trainNow, installer scripts, Install/Uninstall). Fix: Train button now finds the script from the app exe (`Platform.resolvedExecutable`), not the working folder; `mounted` check before setState.
- Notification investigation (read Documents\ZARI_Data\engine_status.json, zari_settings.json, C:\ZARI\zariengine.log): Android Studio open 18:40-~19:25, skipped 10 min after close, predicted 92-98% from 19:35, opened 19:46:30. No toast because of the user's own rule (no toast until 30 min after the app was closed -> ~19:55). Two flaws fixed:
  - ZARIActionEngine.NotifyReady: apps "already warm" count, not only freshly warmed (was up to 10 min extra delay until re-warm). PreloadPlanner NotifyPolicy comment updated.
  - Program.cs: NoteOpen skips apps ZARI itself keeps pre-launched (they are not the user's open app).
- Cloud sync: Settings "Auto Cloud Sync" switch was never read. cloud_sync_manager.dart: automatic syncs (start-up, reconnect) go through `_autoSync()` which checks the setting; manual Retry Sync unchanged.
- Chatbot (chatbot_response_service.dart, chatbot_service.dart, chat_intent.dart, chatbot_screen.dart):
  - Removed invented values (47°C, 62%, 5.8 GB, 73%, 82%, 38%, "WiFi: Connected", charging=Yes, confidence 85% default, "Context Match: HIGH" badge); unknown now "--".
  - "Why did you predict" uses the engine's live prediction (model, second-model agreement, also-likely apps, app in use, real battery/temp); falls back to the last saved Inference-screen record with a note.
  - Engine status from the already-polled `engineStatusProvider` (no file read per question), file read only as fallback.
  - Removed fake "Auto RAM clear 75%" answer (no such setting); honest cloud-sync answer with live on/off; help text: 14 features, real green-mode behaviour; "TODAY'S PREDICTIONS" -> "RECENT".
  - Removed dead ActionType.clearRam/manualCloudSync that replied "executed successfully" without doing anything.
- Checks: dotnet test 92 passed; engine Release build OK; flutter analyze (whole project) no issues; flutter test 97 passed.
- Engine deployed on this PC: C:\ZARI\ZariBackend.exe <- publish build 19:54:28 (old kept as ZariBackend.prev.exe, older prev deleted), started via Startup ZARI_Collector.lnk, pid 15548 at 19:55:24, one engine running.
- build_windows_release.ps1 FAILED: ZARI app (code.exe pid 15856) runs from windows-release\ZARI\app and locked battery_plus_plugin.dll. The script had already deleted app\data, so windows-release\ZARI is incomplete. windows-release\ZARI-windows.zip (56,486,342 bytes, earlier build today) is intact.

Follow-up (user closed the app; "what does accuracy mean on the dashboard and on profile?"):
- Read dashboard_screen.dart, profile_screen.dart, accuracy_chart_card.dart, sqlite_service.getPredictionSummary, app_prefs_service ModelInfo.
- Answer: Dashboard "Accuracy" tile = held-out test accuracy (next app among your N preloads, training_status.json, same as Settings). "Hit rate · 7d" = engine's live launches that were already warm. Dashboard graph + Profile "Model accuracy" ring = Inference-screen predictions opened within 7 min (inference_history), not engine predictions.
- Fixed accuracy_chart_card.dart: showed 100% when nothing was scored yet; now "--". flutter analyze clean.
- Release rebuilt twice (second includes the chart fix): windows-release/ZARI-windows.zip 53.9 MB, app\data\app.so present, installer task fix present.

Follow-up 2 ("notify as soon as an app is warmed?", "what will the model accuracy be?", "is retraining on the whole data the right way?"):
- Windows toast history (AUMID Z.A.R.I.): 3 ZARI toasts today (13:23, 17:06, 17:48) -> toasts work. None due since the 19:55 restart.
- Added toast logging: ZARIActionEngine.Log (set in Program.cs after logPath; first attempt used it before declaration -> CS0165, fixed). Each toast now writes "[Notify] toast: app NN%" to zariengine.log. Test renamed Nothing_warm_means_no_toast. dotnet test 92 passed.
- Release rebuilt (53.9 MB); engine redeployed (publish 20:07:25, started 20:07:39, one engine).
- training_status.json (trained 2026-11-24, 6,086 rows, chronological 80/20, 1,217 test rows): RF top-k 72.1/74.1/80.5/84.1/88.3%; Keras top-1 74.5%; hour baseline 73.1%; macro-F1 0.21. Live 7-day hit rate 75.5% (80/106).
- Finding: the shipped model is fitted on the oldest 80% only; the newest 20% is used for testing and never trained on. Recommended (not done): refit on all rows after the test and install check.

## Outcome
Code fixes done and tested; engine live on this PC; release zip rebuilt with everything.

## Follow-ups
- Offered: rename Profile "Model accuracy" label (misleading).
- Chatbot "remove schedule" still proposes the first schedule (the confirmation shows which one).
- Not committed/pushed.
