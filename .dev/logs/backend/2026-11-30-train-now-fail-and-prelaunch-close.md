---
title: "Train now" exit 99 on other laptop; unused pre-launched IDEs not closed
status: done
created: 2026-11-30
updated: 2026-11-30
area: backend
---
## Request
On another laptop "Train model now" shows "Training failed (exit 99). Check diagnostics log." Find why. Also: heavy apps pre-launched minimised must be closed automatically if the user does not use them.

## Actions
- Read lib/screens/settings/settings_screen.dart (_trainNow), scripts/auto_retrain_service.py (exit codes 0-3 only, needs numpy/pandas/sklearn/tensorflow), ZariBackend/Program.cs (LaunchRetrain, FindRetrainScript), ZariBackend/HeavyAppPrelauncher.cs, ZariBackend/ZARIActionEngine.cs.
- Probe: the Windows Store `python` alias on a PC without real Python exits 9009 with "Python was not found".
- Findings (train): 99 is not one of the script's codes. "Check diagnostics log" pointed to no log: stderr was never read (Python's own errors lost, and an unread pipe can stall the process). On an installed copy the app ran the script without --model-dir, so a good run wrote models to <install>\ZariBackend\bin\Debug\... which the engine never reads.
- Findings (pre-launch): close-after-30-min existed but tracked one window handle; Android Studio swaps windows, so a dead handle dropped the app from tracking while the process kept running. WM_CLOSE alone can be blocked by an "exit?" prompt. Maintain lines only went to the console.
- Edited settings_screen.dart: pass `--model-dir <install>\engine\models` when present; read stdout+stderr; write Documents\ZARI_Data\training_log.txt; show `trainFailReason` (Python missing / package missing / first [ERROR] or last [WARNING] / exit code) + log path. Import zari_data_dir.dart.
- Edited HeavyAppPrelauncher.cs: track by PID + exe (PID reuse check), `Step`/`Next` pure decision, WM_CLOSE to all its windows at 30 min, Kill(entireProcessTree) if still running 60 s later. ZARIActionEngine.MaintainPrelaunches returns lines; Program.cs writes them to the engine log.
- Tests: new test/train_fail_reason_test.dart; new `Unused_prelaunch_is_closed_then_ended` in ZariBackend.Tests/InstalledAppsTests.cs. dotnet test 92 passed; flutter test passed; flutter analyze clean; engine Release build OK.
- scripts/build_windows_release.ps1 rerun: windows-release/ZARI-windows.zip 53.9 MB (includes the installer task fix from earlier today).

Change 2 (user: "30 min is too long, make it 10; close it while minimised without disturbing the user, and only if the user did not use it"):
- HeavyAppPrelauncher.cs: UnusedTimeout 10 min. The WindowGuard stays on the whole time (was 3 min), so the app cannot pop up. At 10 min, if not used, Kill(entireProcessTree) directly. No WM_CLOSE, so no "exit?" prompt over the user's work. Removed CloseGrace/CloseSentAt/GuardFor/WM_CLOSE. Step = Keep/Gone/Used/End.
- Test renamed to `Unused_prelaunch_is_ended_after_10_min_used_one_is_kept`. Settings subtitle: "quietly closed if you do not open it within 10 min".
- dotnet test 92 passed; engine build OK; release zip rebuilt (53.9 MB).

## Outcome
Exact cause of exit 99 not provable from here (no access to that laptop). The new build writes the full output to Documents\ZARI_Data\training_log.txt and shows the reason. Most likely cause: Python or its packages are missing there.

## Follow-ups
- Pre-launch tracking is in memory: if the engine restarts, an already pre-launched IDE is not closed.
- Not committed/pushed.
