// ============================================================
//  Program.cs  –  Z.A.R.I. Intelligence Engine  (v2)
//  Wires up all 10 modules and runs the main prediction loop.
//
//  Integration logic (as specified):
//
//    BEFORE running prediction:
//      IF GreenModeManager.IsGreenModeActive()  → reduce frequency
//      IF NOT PredictionScheduler.IsPredictionAllowed()  → skip
//      IF ResourceSafetyGuard.IsSafeToExecute() → run engine + action
// ============================================================

using System;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using ZariBackend;

try
{

// ── CLI Command Handling ─────────────────────────────────────
//   --upload-model <uid> [--token <firebaseIdToken>]
//   --download-model <uid> [--token <firebaseIdToken>]
// Without --token, the ZARI_ID_TOKEN env var is used.
if (args.Length > 0)
{
    // --open zari:open?apps=edge,whatsapp : a tap on a "pre-warmed" toast (see ToastLauncher).
    if (args[0] == "--open" && args.Length > 1)
        Environment.Exit(ToastLauncher.Open(args[1]) > 0 ? 0 : 1);

    int tokenIdx = Array.IndexOf(args, "--token");
    string? cliToken = tokenIdx >= 0 && tokenIdx + 1 < args.Length ? args[tokenIdx + 1] : null;

    // --check-model [baseDir]: load models/ like the live engine and report.
    if (args[0] == "--check-model")
    {
        string baseDir = args.Length > 1 ? args[1] : AppContext.BaseDirectory;
        var sw = System.Diagnostics.Stopwatch.StartNew();
        var probe = new PredictionEngine(baseDir);
        probe.LoadModel();
        Console.WriteLine($"[check-model] {probe.ActiveModel} loaded in {sw.ElapsedMilliseconds} ms from {Path.Combine(baseDir, "models")}");
        if (probe.Forest?.Metrics is { } m) Console.WriteLine($"[check-model] metrics: {m}");
        Console.WriteLine(probe.Network is { } net
            ? $"[check-model] neural network (verifier/backup): {net.LayerCount} layers, {net.Labels.Count} apps, parity OK"
            : "[check-model] neural network: NOT loaded (zari_mlp.json missing or rejected)");
        var sampleRaw = new RawContext { Timestamp = DateTime.Now, WifiConnected = true, ForegroundAppCount = 4 };
        var sample = probe.PredictNextApp(
            new UserActivityContext { RunningApps = new() { "probe" }, Timestamp = DateTime.Now }, sampleRaw);
        Console.WriteLine($"[check-model] sample prediction: {sample}");
        var withEdge = probe.PredictNextApp(
            new UserActivityContext { RunningApps = new() { "Edge" }, Timestamp = DateTime.Now }, sampleRaw);
        Console.WriteLine($"[check-model] same moment with Edge open: {withEdge}");
        var timer = System.Diagnostics.Stopwatch.StartNew();
        for (int i = 0; i < 100; i++) probe.PredictNextApp(new UserActivityContext { RunningApps = new() { "probe" } }, sampleRaw);
        Console.WriteLine($"[check-model] inference time: {timer.Elapsed.TotalMilliseconds / 100:F2} ms per prediction (forest + network)");
        Environment.Exit(probe.ActiveModel == ModelKind.Forest && probe.Network != null ? 0 : 2);
    }

    // --scan-apps: scan installed apps and show the status of every app the model knows.
    if (args[0] == "--scan-apps")
    {
        AppLocator.FriendlyName = BackgroundDataCollector.GetFriendlyAppName;
        var probe = new PredictionEngine();
        probe.LoadModel();
        var scanLocator = new AppLocator();
        scanLocator.LearnFromRunningProcesses();
        var inv = new InstalledApps();
        var labels = (probe.Forest?.Labels ?? Array.Empty<string>()).Concat(probe.Network?.Labels ?? Array.Empty<string>()).Distinct();
        var rep = inv.Scan(labels, scanLocator);
        Console.WriteLine($"[scan-apps] {rep.InventoryCount} installed apps found in {rep.Elapsed.TotalMilliseconds:F0} ms");
        foreach (var (label, st) in inv.Labels.OrderBy(k => k.Key))
            Console.WriteLine($"  {label,-24} {st.Status,-12} {st.Exe}");
        if (rep.Added.Count > 0) Console.WriteLine($"  new since last scan: {string.Join(", ", rep.Added)}");
        if (rep.Removed.Count > 0) Console.WriteLine($"  removed since last scan: {string.Join(", ", rep.Removed)}");
        Environment.Exit(0);
    }

    // --bench-launch [app ...]: time from launch to first window for preloaded apps.
    // Without app names, every app the model knows is tested (open apps are skipped).
    if (args[0] == "--bench-launch")
    {
        var probe = new PredictionEngine();
        probe.LoadModel();
        int tIdx = Array.IndexOf(args, "--timeout");
        var timeout = tIdx > 0 && tIdx + 1 < args.Length && int.TryParse(args[tIdx + 1], out int secs)
            ? TimeSpan.FromSeconds(secs) : (TimeSpan?)null;
        var names = args.Skip(1).Where((a, i) => a != "--timeout" && (tIdx < 0 || i + 1 != tIdx + 1)).ToList();
        var apps = names.Count > 0 ? names
                 : (probe.Forest?.Labels ?? probe.Network?.Labels ?? (IReadOnlyList<string>)Array.Empty<string>()).ToList();
        AppLocator.FriendlyName = BackgroundDataCollector.GetFriendlyAppName;
        var benchLocator = new AppLocator();
        benchLocator.LearnFromRunningProcesses();
        var scan = new InstalledApps().Scan(apps, benchLocator);   // Start menu / registry / Store paths
        Console.WriteLine($"[bench] Device scan: {scan.InventoryCount} installed apps in {scan.Elapsed.TotalMilliseconds:F0} ms");
        var results = await LaunchBenchmark.RunAsync(apps, benchLocator, timeout);
        Console.WriteLine();
        foreach (var r in results) Console.WriteLine(r);
        Environment.Exit(0);
    }

    if (args[0] == "--upload-model" && args.Length > 1)
    {
        string userId = args[1];
        using var dbContext = new ZariContext();
        var cliLocalData = new LocalDataManager(dbContext);
        var cliCloud = new CloudSyncManager(dbContext, cliLocalData, cliToken);
        var status = await cliCloud.UploadModel(userId);
        Environment.Exit(status.Success ? 0 : 1);
    }
    else if (args[0] == "--download-model" && args.Length > 1)
    {
        string userId = args[1];
        using var dbContext = new ZariContext();
        var cliLocalData = new LocalDataManager(dbContext);
        var cliCloud = new CloudSyncManager(dbContext, cliLocalData, cliToken);
        var status = await cliCloud.DownloadModel(userId);
        Environment.Exit(status.Success ? 0 : 1);
    }
}

// ── Exit diagnostics ─────────────────────────────────────────
// Records why the engine stops, so a silent exit is never a mystery again.
string exitLog = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "engine_exit.log");
void ExitNote(string what)
{
    try { File.AppendAllText(exitLog, $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] pid {Environment.ProcessId}: {what}{Environment.NewLine}"); } catch { }
}
AppDomain.CurrentDomain.UnhandledException += (_, e) => ExitNote($"UNHANDLED {e.ExceptionObject}");
TaskScheduler.UnobservedTaskException += (_, e) => { ExitNote($"unobserved task exception {e.Exception.GetBaseException().Message}"); e.SetObserved(); };
AppDomain.CurrentDomain.ProcessExit += (_, _) => ExitNote($"process exit, code {Environment.ExitCode}{Environment.NewLine}{Environment.StackTrace}");

// ── Single instance per Windows session ──────────────────────
// The startup shortcut, the watchdog and the Flutter app can all start the
// engine; a second copy would double-log snapshots and double-preload.
using var singleInstance = new Mutex(initiallyOwned: true, @"Local\ZARI_Engine", out bool firstInstance);
if (!firstInstance)
{
    Console.WriteLine("[ZARI] Engine already running in this session – exiting.");
    return;
}

// Toast buttons open apps through zari: links handled by this exe.
if (Environment.ProcessPath is { } enginePath) ToastLauncher.Register(enginePath);

// ── Safe Console Wrappers ──────────────────────────────────────
void SafeClear() { try { Console.Clear(); } catch { } }
void SafeColor(ConsoleColor c) { try { Console.ForegroundColor = c; } catch { } }
void SafeReset() { try { Console.ResetColor(); } catch { } }

// ── Banner ────────────────────────────────────────────────────
SafeClear();
SafeColor(ConsoleColor.Cyan);
Console.WriteLine("╔══════════════════════════════════════════════════════════╗");
Console.WriteLine("║          Z . A . R . I .  –  Intelligence Engine        ║");
Console.WriteLine("║       Zero-latency Application Resource Intelligence     ║");
Console.WriteLine("║                     v2.0  |  All Modules Active          ║");
Console.WriteLine("╚══════════════════════════════════════════════════════════╝");
SafeReset();
Console.WriteLine();

// ─────────────────────────────────────────────────────────────
//  Bootstrap
// ─────────────────────────────────────────────────────────────

// ── Module 1: Green Mode Manager ────────────────────────────
var greenMode = new GreenModeManager(new ZariContext());

// ── Module 2: Prediction Scheduler ──────────────────────────
var scheduler = new PredictionScheduler(new ZariContext());

// ── Module 3: Context Awareness Service ─────────────────────
var context   = new ContextAwarenessService(new ZariContext());

// ── Module 4: Prediction Engine ─────────────────────────────
var engine    = new PredictionEngine();
engine.LoadModel();

// ── Module 6: Resource Safety Guard ─────────────────────────
var safety    = new ResourceSafetyGuard();

// ── Module 5: ZARI Action Engine ────────────────────────────
AppLocator.FriendlyName = BackgroundDataCollector.GetFriendlyAppName;
var locator   = new AppLocator();                 // model label -> executable on this PC
var action    = new ZARIActionEngine(greenMode, scheduler, safety, locator);
var userPrefs = new PreloadSettingsSource();      // Flutter settings (preload count, pinned, blacklist)
var health    = new ModelHealth();                // live score of forest vs neural network
var installed = new InstalledApps();              // device scan: installed / uninstalled apps
var lastRetrain = new RetrainClock();
var switches  = new SwitchHistory();               // last 2 apps, for a switch-trained forest
string learnedPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "learned.json");
string? learnedFor = null;                         // forest the file was last written for
DateTime learnedAt = DateTime.MinValue;

// ── Module 8: Local Data Manager ────────────────────────────
var localData = new LocalDataManager(new ZariContext());
var launches  = new LaunchScorer();              // live hit/miss: was a launched app predicted?
var lastProbs = new Dictionary<string, double>(); // previous tick's probabilities, for launch rows
var recentOpen = new RecentlyOpen();             // open now or in the last 30 min: closed ones return only at >= 85%
try { Console.WriteLine($"[Outcome] Launch scoring since {await localData.HitScoringSince():yyyy-MM-dd HH:mm}."); }
catch (Exception ex) { Console.WriteLine($"[Outcome] Could not read hit_scoring_since: {ex.Message}"); }

// ── Module 9: Cloud Sync Manager ────────────────────────────
var cloud     = new CloudSyncManager(new ZariContext(), localData);

// ── Module 10: Energy Monitor ────────────────────────────────
var energy    = new EnergyMonitor();

// ── Module 7: Dashboard Manager ─────────────────────────────
var dashboard = new DashboardManager(new ZariContext(), safety, engine, greenMode, energy);

// ─────────────────────────────────────────────────────────────
//  Log file
// ─────────────────────────────────────────────────────────────
string logPath = Path.Combine(AppContext.BaseDirectory, "zariengine.log");
action.Log = LogLine;
string heartbeatPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", ".heartbeat");
LogLine($"--- SESSION STARTED: {DateTime.Now:yyyy-MM-dd HH:mm:ss} ---");

Console.WriteLine($"[ZARI] DB  : {Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "zari.db")}");   // same as ZariContext
Console.WriteLine($"[ZARI] Log : {logPath}");
Console.WriteLine();

// ─────────────────────────────────────────────────────────────
//  Background Data Collector – runs in parallel, no Flutter needed
// ─────────────────────────────────────────────────────────────
var cts = new CancellationTokenSource();

// Console errors from broken pipe / no attached console — suppress them
try { Console.OutputEncoding = System.Text.Encoding.UTF8; } catch { }

// ── Self-restarting collector supervisor ─────────────────────
// If RunAsync ever exits for ANY reason, this restarts it immediately.
var collectorTask = Task.Run(async () =>
{
    while (!cts.Token.IsCancellationRequested)
    {
        try
        {
            var db        = new ZariContext();
            var collector = new BackgroundDataCollector(db);
            await collector.RunAsync(cts.Token);
        }
        catch (OperationCanceledException) { break; }
        catch (Exception ex)
        {
            try { File.AppendAllText(Path.Combine(AppContext.BaseDirectory, "zariengine.log"),
                $"[{DateTime.Now:HH:mm:ss}] [Supervisor] Collector crashed, restarting: {ex.Message}\n"); } catch { }
        }
        // Brief pause before restart to avoid tight crash loop
        try { await Task.Delay(TimeSpan.FromSeconds(5), cts.Token); } catch { break; }
    }
});

// Graceful shutdown on Ctrl+C or process exit
try { Console.CancelKeyPress += (_, e) => { e.Cancel = true; cts.Cancel(); }; } catch { }
AppDomain.CurrentDomain.ProcessExit += (_, _) => cts.Cancel();

// ─────────────────────────────────────────────────────────────
//  Weekly Auto-Retrain Checker
//  Every 24 hours: reads training_status.json.
//  If last training was 7+ days ago → fires auto_retrain_service.py
// ─────────────────────────────────────────────────────────────
_ = Task.Run(async () =>
{
    // Wait 5 minutes after startup before first check
    await Task.Delay(TimeSpan.FromMinutes(5), cts.Token).ContinueWith(_ => { });

    while (!cts.Token.IsCancellationRequested)
    {
        try
        {
            string statusPath = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
                "ZARI_Data", "training_status.json");

            bool shouldRetrain = true;
            if (File.Exists(statusPath))
            {
                string json = await File.ReadAllTextAsync(statusPath);
                using var doc = System.Text.Json.JsonDocument.Parse(json);
                if (doc.RootElement.TryGetProperty("trained_at", out var ta) &&
                    DateTime.TryParse(ta.GetString(), out DateTime trainedAt))
                {
                    double daysSince = (DateTime.Now - trainedAt).TotalDays;
                    shouldRetrain = daysSince >= 7.0;
                    Console.WriteLine($"[WeeklyRetrain] Last trained {daysSince:F1} days ago. " +
                                      $"Retrain: {shouldRetrain}");
                }
            }
            else
            {
                Console.WriteLine("[WeeklyRetrain] No training_status.json found — triggering initial train.");
            }

            // No model yet (new user, or a returning user whose ZARI_Data has data but no model): train now.
            if (engine.ActiveModel == ModelKind.Frequency) LaunchRetrain("no model yet");
            else if (shouldRetrain) LaunchRetrain("weekly schedule");
        }
        catch (Exception ex)
        {
            Console.WriteLine($"[WeeklyRetrain] Error: {ex.Message}");
        }

        // Check again in 24 hours
        try { await Task.Delay(TimeSpan.FromHours(24), cts.Token); }
        catch (OperationCanceledException) { break; }
    }
});


// ─────────────────────────────────────────────────────────────
//  Installed-apps scan: at startup and every 10 minutes.
//  Uninstalled apps are dropped from predictions at once; if the model
//  still knows one, a retrain removes it from the model too.
// ─────────────────────────────────────────────────────────────
_ = Task.Run(async () =>
{
    try { await Task.Delay(TimeSpan.FromSeconds(20), cts.Token); } catch { return; }
    while (!cts.Token.IsCancellationRequested)
    {
        try
        {
            var labels = (engine.Forest?.Labels ?? Array.Empty<string>())
                .Concat(engine.Network?.Labels ?? Array.Empty<string>()).Distinct().ToList();
            var report = installed.Scan(labels, locator);
            var notAvail = installed.Unavailable;
            Console.WriteLine($"[InstalledApps] {report.InventoryCount} apps on this PC, scanned in " +
                              $"{report.Elapsed.TotalMilliseconds:F0} ms" +
                              (report.Added.Count > 0 ? $" | new: {string.Join(", ", report.Added)}" : "") +
                              (report.Removed.Count > 0 ? $" | removed: {string.Join(", ", report.Removed)}" : "") +
                              (notAvail.Count > 0 ? $" | not predicted (not installed): {string.Join(", ", notAvail.OrderBy(x => x))}" : ""));
            if (report.Added.Count > 0 || report.Removed.Count > 0)
                LogLine($"[{DateTime.Now:HH:mm:ss}] [InstalledApps] new: {string.Join(", ", report.Added)} | removed: {string.Join(", ", report.Removed)}");
            if (report.NewlyUninstalledLabels.Count > 0)
                LaunchRetrain($"uninstalled: {string.Join(", ", report.NewlyUninstalledLabels)}");
        }
        catch (Exception ex) { LogLine($"[{DateTime.Now:HH:mm:ss}] [InstalledApps] scan failed: {ex.Message}"); }
        try { await Task.Delay(TimeSpan.FromMinutes(10), cts.Token); } catch { break; }
    }
});

// (No demo schedule is seeded any more: it silently blocked predictions every
//  Sunday 20:00-23:00. Schedules come from the Flutter Scheduler.)

// ── Daily database maintenance (spec FR8.1) ───────────────────
_ = Task.Run(async () =>
{
    while (!cts.Token.IsCancellationRequested)
    {
        try
        {
            using var mdb = new ZariContext();
            int removed = await new LocalDataManager(mdb).Maintain();
            if (removed > 0) LogLine($"[{DateTime.Now:HH:mm:ss}] [Maintenance] removed {removed} outdated rows");
        }
        catch (Exception ex) { LogLine($"[{DateTime.Now:HH:mm:ss}] [Maintenance] {ex.Message}"); }
        try { await Task.Delay(TimeSpan.FromHours(24), cts.Token); } catch { break; }
    }
});

// ── Location (spec FR3.2): Windows Location Service, every 30 min ──
LocationReading? location = null;
_ = Task.Run(async () =>
{
    try { await Task.Delay(TimeSpan.FromSeconds(30), cts.Token); } catch { return; }
    while (!cts.Token.IsCancellationRequested)
    {
        location = await LocationProbe.ReadAsync();
        Console.WriteLine($"[Location] {location.Status}" +
                          (location.Latitude is double la ? $" ({la:F2}, {location.Longitude:F2})" : ""));
        try { await Task.Delay(TimeSpan.FromMinutes(30), cts.Token); } catch { break; }
    }
});

Console.WriteLine();
Console.WriteLine("[ZARI] Collector running. Intelligence loop starting in background.");
Console.WriteLine("─────────────────────────────────────────────────────────");

// ─────────────────────────────────────────────────────────────
//  Main Intelligence Loop — every 3 s (15 s in Green Mode), spec FR10.2.
//  Slow probes (Wi-Fi, power, temperature: PowerShell/WMI) are cached
//  for 30 s, so a 3 s loop stays cheap.
// ─────────────────────────────────────────────────────────────
int tick = 0;
RawContext? rawCache = null;
DateTime rawAt = DateTime.MinValue, lastSnapshotAt = DateTime.MinValue;
(int Hits, int Misses, double? Rate) hitRate = (0, 0, null);
var engineStatus = new EngineStatus();
string statusPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "engine_status.json");
var cpuClock = System.Diagnostics.Stopwatch.StartNew();
TimeSpan cpuAtStart = System.Diagnostics.Process.GetCurrentProcess().TotalProcessorTime;

_ = Task.Run(async () =>
{
  while (!cts.Token.IsCancellationRequested)
  {
    tick++;
    TimeSpan interval = TimeSpan.FromSeconds(3);
    try
    {
        DateTime now = DateTime.Now;

        // ── User settings (shared with the Flutter app) ───────
        var prefs = userPrefs.Current;
        greenMode.ExternalState       = prefs.GreenMode;
        greenMode.GreenIntervalSeconds = prefs.GreenIntervalSeconds;
        scheduler.ExternalRules       = prefs.Schedules;
        safety.MaxCpuTemperatureC     = prefs.TempThresholdC;
        safety.MinBatteryPercent      = prefs.BatteryThresholdPct;
        safety.MaxRamPercent          = prefs.RamThresholdPct;
        context.TriggerBootEnabled    = prefs.TriggerBoot;
        context.TriggerUnlockEnabled  = prefs.TriggerUnlock;
        context.TriggerAudioEnabled   = prefs.TriggerAudio;
        action.PinnedApps             = prefs.PinnedApps;   // protected from zombie cleanup
        action.GamingSnoozeNotifications = prefs.GamingSnoozeNotifications;
        action.GamingKeepScreenOn     = prefs.GamingKeepScreenOn;
        action.GamingModeAuto         = prefs.GamingModeAuto;
        engineStatus.UserRole         = prefs.UserRole;

        bool isGreen = false;
        try { interval = await greenMode.GetPollInterval(); isGreen = await greenMode.IsGreenModeActive(); } catch { }
        engineStatus.Reset(now, interval, isGreen);

        if (tick % 10 == 1)
        {
            Console.WriteLine();
            SafeColor(ConsoleColor.DarkGray);
            Console.WriteLine($"[{now:HH:mm:ss}] ── Tick #{tick} ──────────────────────────────────────");
            SafeReset();
        }

        // Heartbeat every tick: the watchdog restarts the engine only when this goes stale.
        try { File.WriteAllText(heartbeatPath, now.ToString("yyyy-MM-ddTHH:mm:ss")); } catch { }

        // ── Module 3: Capture context ─────────────────────────
        var ctx = await context.CaptureUserActivity();
        // Every tick, before the guards, like ContextLogs (the training source): only apps the forest knows count.
        switches.Observe(AppName.Normalize(ctx.ActiveApplication), now, a => engine.Forest?.Labels.Contains(a) == true);
        engineStatus.ActiveApp = ctx.ActiveApplication;
        engineStatus.OpenApps = ctx.RunningApps;
        engineStatus.Audio = context.CurrentAudio;

        // ── Live probes BEFORE the guards, so the safety guard always sees fresh readings ──
        if (rawCache == null || now - rawAt > TimeSpan.FromSeconds(30))
        {
            try { rawCache = await BackgroundDataCollector.CaptureRawContextAsync(); rawAt = now; }
            catch (Exception ex) { LogLine($"[{now:HH:mm:ss}] [Context] live probe failed: {ex.Message}"); }
        }
        var raw = (rawCache ?? PredictionEngine.DefaultRaw(ctx)) with { Timestamp = now, ForegroundAppCount = Math.Max(1, ctx.RunningApps.Count) };
        safety.ReportCpuTemperature(raw.CpuTemperatureC);

        // "Engine learned" screen: rewritten for each new model, and hourly for the current context.
        if (engine.Forest is { } learnedForest && (learnedForest.TrainedAt != learnedFor || now - learnedAt > TimeSpan.FromHours(1)))
        {
            try
            {
                LearnedHabits.Write(learnedPath, LearnedHabits.Build(learnedForest, raw, switches.Prev1, switches.Prev2));
                learnedFor = learnedForest.TrainedAt;
                learnedAt  = now;
            }
            catch (Exception ex) { LogLine($"[{now:HH:mm:ss}] [Learned] {ex.Message}"); }
        }

        try { foreach (var l in action.MaintainPrelaunches()) { Console.WriteLine(l); LogLine($"[{now:HH:mm:ss}] {l}"); } }
        catch (Exception ex) { LogLine($"[Prelaunch] {ex.Message}"); }

        // Gaming mode (FR7.3/7.4): detect a game and apply the booster switches.
        try { var g = action.CheckAndApplyGamingOptimization(); engineStatus.Game = g.IsGameRunning ? g.ActiveGameName : null; }
        catch (Exception ex) { LogLine($"[{now:HH:mm:ss}] [Gaming] {ex.Message}"); }

        // Learn where this PC's apps live (label -> exe), about once a minute.
        if (now - locator.LastLearnedAt > TimeSpan.FromMinutes(1))
        {
            try { locator.LearnFromRunningProcesses(); }
            catch (Exception ex) { LogLine($"[{now:HH:mm:ss}] [AppLocator] {ex.Message}"); }
        }

        // Every 10 ticks: hit rate for the dashboard.
        if (tick % 10 == 1)
        {
            try { hitRate = await localData.GetHitRate(); } catch { }
        }

        // Predictions run even with no app open (e.g. a fresh desktop after boot):
        // that is exactly when the first app is about to be opened.

        // ── Snapshot of open apps for training, once a minute ─
        if (ctx.RunningApps.Count > 0 && now - lastSnapshotAt > TimeSpan.FromMinutes(1))
        {
            lastSnapshotAt = now;
            using var snapDb = new ZariContext();
            snapDb.AppSnapshots.Add(new AppSnapshot { Timestamp = now, WifiSsid = ctx.WifiSsid, RunningApps = string.Join(",", ctx.RunningApps) });
            await snapDb.SaveChangesAsync();
        }

        // ── Guards: settings switch, schedule, safety ─────────
        if (!prefs.PredictionEnabled)
        {
            engineStatus.Blocked = "prediction engine turned off in Settings";
            launches.Reset();   // no predictions now: launches are not scored
            continue;
        }
        if (!await scheduler.IsPredictionAllowed(now))
        {
            engineStatus.Blocked = "blocked by your prediction schedule";
            launches.Reset();
            if (isGreen) energy.CalculateEnergySavings(interval.TotalHours);
            if (tick % 10 == 1) LogLine($"[{now:HH:mm:ss}] BLOCKED by schedule.");
            continue;
        }
        // RAM at or over its limit (Safety screen): stop predicting, not only preloading.
        if (safety.RamOverLimit() is string ramWhy)
        {
            engineStatus.Blocked = $"predictions paused: {ramWhy}";
            engineStatus.SafetyReason = ramWhy;
            launches.Reset();
            if (tick % 10 == 1) LogLine($"[{now:HH:mm:ss}] PAUSED: {ramWhy}.");
            continue;
        }
        bool safe = safety.IsSafeToExecute();
        engineStatus.SafetyReason = safety.LastBlockReason;

        // ── Module 4: Run both models (predictions continue while unsafe; only preloading stops) ──
        engine.ReloadIfChanged();   // picks up a new model after auto-retrain
        // New user: no model trained on this PC's data yet, so predict nothing (data keeps being collected).
        if (engine.ActiveModel == ModelKind.Frequency)
        {
            engineStatus.Blocked = "learning your habits: no model trained on your data yet";
            launches.Reset();
            continue;
        }
        var forestScores  = engine.ScoreForest(raw, switches);
        var networkScores = engine.ScoreNetwork(raw);

        // "Open" = a visible window OR the app's process running in the tray/background.
        var knownLabels = (forestScores?.Labels ?? Enumerable.Empty<string>())
            .Concat(networkScores?.Labels ?? Enumerable.Empty<string>()).Concat(prefs.PinnedApps);
        var openApps = ctx.RunningApps.Concat(locator.RunningLabels(knownLabels)).ToList();
        var excluded = recentOpen.Update(openApps, now);   // open apps + apps closed under 30 min ago
        // Toast for an app waits 30 min after the user closes it; an IDE ZARI keeps pre-launched is not the user's.
        action.NoteOpen(openApps.Where(a => !action.IsPrelaunchedByZari(AppName.Normalize(a))));
        var openSet = new HashSet<string>(excluded);
        var notInstalled = installed.Unavailable;   // uninstalled / never found on this PC

        // ── Live hit rate: an app ZARI can predict was just launched – was it ready? ──
        //    (apps ZARI pre-launched itself are skipped: they would score their own hit)
        var predictable = new HashSet<string>(knownLabels.Select(AppName.Normalize).Except(notInstalled.Select(AppName.Normalize)));
        foreach (var app in launches.NewlyOpened(openApps))
        {
            if (!predictable.Contains(app) || action.IsPrelaunchedByZari(app)) continue;
            bool hit = launches.WasReady(app);
            try { await localData.SaveInferenceResult(new PredictionResult { PredictedApp = app, ConfidenceScore = lastProbs.GetValueOrDefault(app), PredictedAt = now },
                                                      hit ? Outcome.Hit : Outcome.Miss); }
            catch (Exception ex) { LogLine($"[{now:HH:mm:ss}] [Outcome] save failed: {ex.Message}"); }
            health.OnLaunch(app);
            LogLine($"[{now:HH:mm:ss}] [Outcome] launched {app}: {(hit ? "HIT (was ready)" : "miss")}");
        }

        // Each model's own picks, so both get a live hit rate (shadow scoring).
        int slots = Math.Clamp(prefs.MaxPreloadApps, 1, PreloadSettings.MaxSlots);
        foreach (var (name, sc) in new[] { (ModelHealth.Forest, forestScores), (ModelHealth.Network, networkScores) })
        {
            if (sc == null) continue;
            health.SetPicks(name, PreloadPlanner.RankClosedApps(sc.Labels, sc.Probs, openSet, notInstalled).Take(slots).Select(r => r.App));
        }
        if (health.UpdatePrimary(forestScores != null, networkScores != null))
        {
            string why = $"{health.Stats(ModelHealth.Forest)} vs {health.Stats(ModelHealth.Network)}";
            Console.WriteLine($"[ModelHealth] Primary model is now: {health.Primary} ({why})");
            LogLine($"[{now:HH:mm:ss}] [ModelHealth] primary -> {health.Primary} ({why})");
        }

        var primary = health.Primary == ModelHealth.Network && networkScores != null
            ? networkScores
            : forestScores ?? networkScores ?? engine.ScoreFallback(ctx, raw);
        var verifier = ReferenceEquals(primary, forestScores) ? networkScores
                     : ReferenceEquals(primary, networkScores) ? forestScores : null;

        var plan = PreloadPlanner.Plan(primary.Labels, primary.Probs, verifier?.Labels, verifier?.Probs,
                                       openApps, prefs, notInstalled, recentlyClosed: excluded);
        var prediction = engine.ToResult(primary, plan);
        launches.SetPicks(plan.Picks.Select(p => p.App));
        lastProbs = primary.Labels.Zip(primary.Probs).GroupBy(x => AppName.Normalize(x.First))
                                  .ToDictionary(g => g.Key, g => g.Max(x => x.Second));
        engineStatus.Prediction = prediction;
        engineStatus.Plan = plan;

        if (prediction is null)
        {
            engineStatus.Blocked = "every app the model knows is already open";
            continue;
        }

        energy.RecordPrediction(safe && prediction.ShouldPreload && prefs.PreloadEnabled);

        // ── Module 5: Preload exactly the user's number of apps ──
        if (!safe)
        {
            engineStatus.Blocked = $"preloading paused for safety: {safety.LastBlockReason}";
            if (tick % 10 == 1) LogLine($"[{now:HH:mm:ss}] BLOCKED by safety guard ({safety.LastBlockReason}).");
        }
        else if (!prefs.PreloadEnabled)
            engineStatus.Blocked = "preloading turned off in Settings";
        else if (plan.Picks.Count > 0)
        {
            static string Name(ModelKind k) => k switch { ModelKind.Forest => "Random Forest", ModelKind.Network => "DNN", _ => k.ToString() };
            engineStatus.Warm = await action.ExecutePreloads(plan, prefs.NotifyConfidence, cts.Token, prefs.PrelaunchHeavyApps,
                                                             prefs.PredictionNotifications, Name(primary.Model),
                                                             verifier != null ? Name(verifier.Model) : null);
        }

        // ── Module 10: Energy accounting ─────────────────────
        if (isGreen) energy.CalculateEnergySavings(interval.TotalHours);

        // ── Module 7: Console dashboard (every 20 ticks ≈ 1 min) ──
        if (tick % 20 == 0)
        {
            await dashboard.PrintSummary();
            Console.WriteLine(hitRate.Rate is double r
                ? $"[Outcome] 7-day hit rate: {r:P1} ({hitRate.Hits} hits / {hitRate.Hits + hitRate.Misses} scored) | model: {engine.ActiveModel}"
                : $"[Outcome] No scored predictions yet | model: {engine.ActiveModel}");
            Console.WriteLine($"[ModelHealth] primary={health.Primary} | live: {health.Stats(ModelHealth.Forest)} | {health.Stats(ModelHealth.Network)}");
        }

        if (tick % 10 == 1)
            LogLine($"[{now:HH:mm:ss}] Apps: {string.Join(",", ctx.RunningApps)} | " +
                    $"Pred: {prediction.PredictedApp} ({prediction.ConfidenceScore:P1}) | Green: {isGreen}");
    }
    catch (Exception ex)
    {
        engineStatus.Blocked = $"error: {ex.Message}";
        SafeColor(ConsoleColor.Red);
        Console.WriteLine($"[ERROR] {ex.Message}");
        SafeReset();
        LogLine($"[ERROR] {ex.Message}");
    }
    finally
    {
        // ── Status for the Flutter dashboard (every tick, atomic write) ──
        try
        {
            var (warmedB, freedB, zombies) = action.RamManagedToday();
            var battery = ResourceSafetyGuard.GetBattery();
            double cpuPct = cpuClock.Elapsed.TotalSeconds > 0
                ? (System.Diagnostics.Process.GetCurrentProcess().TotalProcessorTime - cpuAtStart).TotalSeconds
                  / cpuClock.Elapsed.TotalSeconds / Environment.ProcessorCount * 100 : 0;
            engineStatus.Write(statusPath, safety, battery, hitRate, health, location, installed, warmedB, freedB, zombies,
                         engine.ActiveModel.ToString(), cpuPct);
        }
        catch { }

        // The wait lives in finally, so every `continue` above still waits one interval.
        try { await Task.Delay(interval, cts.Token).ConfigureAwait(false); }
        catch { if (!cts.IsCancellationRequested) await Task.Delay(TimeSpan.FromSeconds(3)); }
    }
  }  // end while
}); // end Task.Run

// ── Keep process alive forever ────────────────────────────────
// collectorTask is a supervisor loop (never ends), but as extra safety
// we also await an infinite task — process can only exit via cts.Cancel()
var neverTask = new TaskCompletionSource<bool>().Task;
cts.Token.Register(() => { /* cancelled — let process exit cleanly */ });
await Task.WhenAny(collectorTask, neverTask);
// If collectorTask somehow ended, keep spinning
while (!cts.Token.IsCancellationRequested) { await Task.Delay(TimeSpan.FromSeconds(30)); }



// ─────────────────────────────────────────────────────────────
//  Helper
// ─────────────────────────────────────────────────────────────
void LogLine(string line)
{
    try { File.AppendAllText(logPath, line + Environment.NewLine); }
    catch { /* silent */ }
}

// Starts auto_retrain_service.py (fire-and-forget), at most once per 6 hours.
// The script is found via ZARI_SCRIPTS, zari_repo.txt next to the exe (written
// by the installer), or the build-folder layout; it writes straight into this
// engine's models folder, which the engine hot-reloads.
void LaunchRetrain(string reason)
{
    if (DateTime.Now - lastRetrain.At < TimeSpan.FromHours(6))
    {
        Console.WriteLine($"[Retrain] Skipped ({reason}): last retrain started {lastRetrain.At:HH:mm}.");
        return;
    }
    string? script = FindRetrainScript();
    if (script == null)
    {
        Console.WriteLine($"[Retrain] auto_retrain_service.py not found (set ZARI_SCRIPTS or zari_repo.txt) – {reason}");
        return;
    }
    string modelDir = Path.Combine(AppContext.BaseDirectory, "models");
    Console.WriteLine($"[Retrain] Launching ({reason}): {script}");
    LogLine($"[{DateTime.Now:HH:mm:ss}] [Retrain] {reason}");
    System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo
    {
        FileName        = "python",
        Arguments       = $"\"{script}\" --no-multiuser --switch-events --model-dir \"{modelDir}\"",
        UseShellExecute = false,
        CreateNoWindow  = true,
    })?.Dispose();
    lastRetrain.At = DateTime.Now;
}

static string? FindRetrainScript()
{
    var candidates = new List<string>();
    if (Environment.GetEnvironmentVariable("ZARI_SCRIPTS") is { Length: > 0 } env)
        candidates.Add(Path.Combine(env, "auto_retrain_service.py"));
    string repoFile = Path.Combine(AppContext.BaseDirectory, "zari_repo.txt");
    if (File.Exists(repoFile))
        candidates.Add(Path.Combine(File.ReadAllText(repoFile).Trim(), "scripts", "auto_retrain_service.py"));
    candidates.Add(Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "..", "..", "scripts", "auto_retrain_service.py")));
    return candidates.FirstOrDefault(File.Exists);
}
}
catch (Exception ex)
{
    string crashLog = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "zari_startup_crash.log");
    File.WriteAllText(crashLog, $"[{DateTime.Now}] CRASH:\n{ex}\n");
}

sealed class RetrainClock { public DateTime At = DateTime.MinValue; }
