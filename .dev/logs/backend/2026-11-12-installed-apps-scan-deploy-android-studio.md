---
title: Installed-apps scan, engine install, Android Studio preload, spec gap review
status: done
created: 2026-11-12
updated: 2026-11-12
area: backend
---
## Request
Scan the device for installed/uninstalled apps so old data is not predicted; install the new engine; report app size; connect all graph nodes after install; preload Android Studio properly; compare the project against the SDS + 60% Implementation PDF in .dev/rough/thesis.

## Actions
- New ZariBackend/InstalledApps.cs: inventory from Start-menu .lnk (IShellLinkW), Uninstall registry keys (+InstallLocation fallback), Store packages (AppModel repository + AppxManifest; helper exes like SpotifyMigrator kept as "installed, no exe"). Per model label: installed / uninstalled (was installed, now gone) / not_found. Change log (installed/uninstalled, max 200). Documents\ZARI_Data\installed_apps.json.
- Engine (Program.cs): scan 20 s after start + every 10 min; uninstalled/not_found labels excluded from predictions, shadow scoring and preloads (PreloadPlanner notInstalled param); newly uninstalled model app -> LaunchRetrain (max once per 6 h). `--scan-apps` CLI. Single-instance mutex Local\ZARI_Engine.
- LaunchRetrain/FindRetrainScript: ZARI_SCRIPTS env, zari_repo.txt next to exe, or build layout; passes --model-dir <engine>\models. (Before: installed engine at C:\ZARI could never find the script.)
- Python: load_uninstalled_labels() + build_labels(uninstalled=) drops confirmed-uninstalled apps; --installed-apps flag; pipeline test isolated from real file; new unit test.
- AppLocator: Revalidate() (drops vanished paths, clears cache), Learn(overwrite:false) for inventory, SystemApps/host filter, prefix match ("antigravity" ~ "antigravity ide"), other fixed drives' roots searched, FriendlyName delegate (decoupled for tests).
- ResourceSafetyGuard: real RAM (GlobalMemoryStatusEx; before: own process working set + invented 65% fallback), battery < 20% block (spec), CPU >= 90 °C block (spec says 40 °C; this PC reads 44-70 °C, avg 62), LastBlockReason.
- AppWarmer: JVM IDE profile (bin, jbr, lib jars largest first, core plugins, all plugin jars), budget = free RAM - 3 GB, up to 3 GB.
- HeavyAppPrelauncher.cs (opt-in setting "Pre-launch Heavy Apps", off by default): starts JVM IDEs when model pick >= 85% (spec LI-2) and >= notify confidence, >= 6 GB free RAM, minimises without focus, closes if unused 30 min.
- Flutter: prelaunchHeavyApps pref + Settings toggle + published key; installed apps re-scan every 10 min (was once per session).
- LaunchBenchmark: window titles, splash vs main window, --timeout; device scan before bench.
- Tests: InstalledAppsTests (6), HeavyAppPrelauncherTests (8 incl. theory rows). C# 52/52, Python 7/7, Flutter analyze clean, Flutter 69/69, flutter build windows --release ok.
- Deploy: backed up old C:\ZARI\ZariBackend.exe (Aug 28) to .dev/rough/engine-backup-2026-11-12/; published self-contained single file; stopped user-session engine; copied; wrote C:\ZARI\zari_repo.txt; started; second start exits (mutex). Live scan ran at 20:11:23.
- graphify --update: AST 92 changed code files; 23 docs semantic (1 subagent, all read fully); 35 app icons skipped; 5 deleted files pruned. Result 3,398 nodes / 5,557 edges / 169 communities; dangling edges 186 -> 0, missing 0, self-loops 1. Shrink guard overridden (force) because 6 old semantic node ids of re-extracted files (public/index.html, windows/CMakeLists.txt, zari_labels.txt) were replaced. INDEX.md left partial (edited after the agent read it) - retried next --update. Bridge node `environment` is a name collision (C# Environment vs pubspec key), not a real link.
- FR2.3 fix: C# zombie cleanup now receives the user's pinned apps (action.PinnedApps from zari_settings.json); before it was called with none. Redeployed (engine built 20:22, running PID 18740; scan 20:22:56).

## Outcome
- Model app status on this PC: all installed except "gun" (not_found). Android Studio found at D:\Andriod Studio (HDD, folder misspelled) via Start-menu shortcut.
- Android Studio: files warmed (2.7 GB, 26 s background, first time); splash 1.1 s, main window 6.9 s even fully cached (JVM/IDE CPU start-up). With pre-launch: Start-menu launch while running = 979 ms.
- Sizes: engine 76.9 MB single exe (C:\ZARI 93 MB incl. log/db/models); Flutter release folder 114 MB (44 MB are unneeded .lib link libraries -> ~70 MB to ship; 19.8 MB intro video); models 1.9 MB.
- An elevated engine (PID 9244, session 0, started 6:13 PM, likely a SYSTEM startup task) could not be stopped without admin.

## Follow-ups
- Admin: find/stop the session-0 engine (Task Scheduler) and point it at C:\ZARI or remove it.
- Turn on Settings -> Pre-launch Heavy Apps if Android Studio should open in < 1 s.
- Spec gaps (see final reply): FR4.2 encryption, FR8.1 SQLite optimize UI, FR8.2 merge UI, FR3.1 trigger toggles, FR3.2 location, FR7.1 pipeline tracker, FR10.2 3 s/15 s polling (engine uses 10 s/30 s), temperature threshold, dataset size/metrics claims in the PDF.
- Say "push" to commit.
