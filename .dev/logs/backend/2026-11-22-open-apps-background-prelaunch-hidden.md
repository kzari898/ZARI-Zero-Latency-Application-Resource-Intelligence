---
title: Never predict running/tray apps; pre-launched apps hidden from the first window; games preloaded in background
status: done
created: 2026-11-22
updated: 2026-11-22
area: backend
---
## Request
Sometimes the engine predicts an app that is already open: check and fix. Heavy apps (games, Android Studio) should be loaded in the background; lately they show on screen and take too long to minimise. Either load them fully in the background, or keep them minimised from the start.

## Findings
- "Open" meant "has a visible window". Apps running in the tray/background (WhatsApp.Root, ms-teams, Spotify, Steam -silent, Edge startup boost via HKCU Run `--no-startup-window`) counted as closed, so they were predicted, warmed and toasted. Seen live: the old engine predicted whatsapp 58-77% while WhatsApp.Root.exe was running in the tray (zariengine.log 02:15-02:16).
- Pre-launch waited for the IDE's main frame (about 7 s) before minimising, so the splash screen and loading window stayed visible the whole time.
- Games were never pre-launched (JVM IDEs only) and got the small 512 MB warm budget with exe/dll-type files only.

## Actions
- ZariBackend/AppLocator.cs: `RunningLabels(labels)` = labels whose resolved exe has a running process (window or not).
- ZariBackend/Program.cs: open set = visible-window apps + RunningLabels(forest + network labels + pinned); used for model health, PreloadPlanner.Plan and ToResult. (`open_apps` in engine_status.json still lists windowed apps only.)
- ZariBackend/HeavyAppPrelauncher.cs: new `WindowGuard`, a WinEvent hook (EVENT_OBJECT_SHOW / FOREGROUND / MINIMIZEEND, own thread + message loop) installed before Process.Start. It hides the splash, minimises every other window of that exe without activating it, and gives focus back. A foreground/restore within 1.5 s of real user input = the user took over, so the guard steps aside. Active for 3 min (GuardFor), then the old Maintain rule applies. The process also starts with ProcessWindowStyle.Minimized. Maintain disposes the guard.
- ZariBackend/AppWarmer.cs: `LooksLikeGame` (steamapps\common, Epic Games except Launcher, XboxGames, GOG Games, \Games\). Games get the IDE-sized budget (free RAM - 3 GB, 512 MB-3 GB, 20,000 files) over all file types. FilesToWarm: Unreal `Binaries\Win64` exe roots at the game folder, so Content\Paks is reached.
- Tests (ZariBackend.Tests/InstalledAppsTests.cs): game file warming incl. Unreal paks, game path recognition (4 cases), running-without-window counts as open.
- Ran: dotnet build -warnaserror (clean), dotnet test 77/77. Live guard check (scratchpad harness, charmap.exe): window ended minimised, on screen for about 3 polls of 2 ms. Before, the splash stayed up until the main frame appeared.
- Deployed: dotnet publish -c Release, stopped the engine, kept C:\ZARI\ZariBackend.prev.exe/.pdb, copied the new exe/pdb, started it hidden (pid 11528). Status after restart: WhatsApp/Teams in the background are excluded; the forest gives the remaining closed apps ~0%, so the status says "every app the model knows is already open".

- Follow-up request (same day): exception for Edge and Steam. AppLocator.WindowOnlyApps = {edge, steam client webhelper}: they run hidden from boot (startup boost / -silent), so they count as open only with a visible window. Test extended (edge learned to a running exe is not reported). Build clean, 77/77, republished and redeployed (pid 11032). C:\ZARI\ZariBackend.prev.exe is still the original pre-2026-11-22 engine.

## Outcome
Done and live. Not verified by me: a real Android Studio pre-launch with the guard (Android Studio was already open), or a game warm.

## Follow-ups
- Edge (startup boost) and Steam (-silent) are exempt: predicted whenever they have no window. Not checked live with Edge windowless (an Edge window was open); covered by the unit test.
- Games are not started in the background on purpose: fullscreen games switch the display mode and play audio when they start, which minimising cannot hide.
- Not committed. Say "push" to commit and merge to main.
