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
        var sample = probe.PredictNextApp(
            new UserActivityContext { RunningApps = new() { "probe" }, Timestamp = DateTime.Now },
            new RawContext { Timestamp = DateTime.Now, WifiConnected = true, ForegroundAppCount = 4 });
        Console.WriteLine($"[check-model] sample prediction: {sample}");
        Environment.Exit(probe.ActiveModel == ModelKind.Forest ? 0 : 2);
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
var action    = new ZARIActionEngine(greenMode, scheduler, safety);

// ── Module 8: Local Data Manager ────────────────────────────
var localData = new LocalDataManager(new ZariContext());
var outcomes  = new PredictionOutcomeTracker();   // live hit/miss scoring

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
LogLine($"--- SESSION STARTED: {DateTime.Now:yyyy-MM-dd HH:mm:ss} ---");

Console.WriteLine($"[ZARI] DB  : {Path.Combine(AppContext.BaseDirectory, "zari.db")}");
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

            if (shouldRetrain)
            {
                // Find script relative to the binary
                string scriptDir  = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory,
                    "..", "..", "..", "..", "..", "..", "scripts"));
                string scriptPath = Path.Combine(scriptDir, "auto_retrain_service.py");

                if (File.Exists(scriptPath))
                {
                    Console.ForegroundColor = ConsoleColor.Magenta;
                    Console.WriteLine($"[WeeklyRetrain] Launching: {scriptPath}");
                    Console.ResetColor();

                    var psi = new System.Diagnostics.ProcessStartInfo
                    {
                        FileName               = "python",
                        Arguments              = $"\"{scriptPath}\" --no-multiuser",
                        UseShellExecute        = false,
                        RedirectStandardOutput = false,
                        RedirectStandardError  = false,
                        CreateNoWindow         = true,
                    };
                    System.Diagnostics.Process.Start(psi);
                    // Fire-and-forget — let the training script run independently
                }
                else
                {
                    Console.WriteLine($"[WeeklyRetrain] Script not found at: {scriptPath}");
                }
            }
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
//  Demo: add a test schedule (8 PM – 11 PM every Sunday)
// ─────────────────────────────────────────────────────────────
try
{
    var existingSchedules = await scheduler.GetSchedules();
    if (existingSchedules.Count == 0)
    {
        await scheduler.AddSchedule(
            dayOfWeek: 7,
            startTime: new TimeSpan(20, 0, 0),
            endTime:   new TimeSpan(23, 0, 0));
        Console.WriteLine("[ZARI] Demo schedule added (Sun 20:00–23:00).");
    }
}
catch (Exception ex)
{
    Console.WriteLine($"[ZARI] Schedule seed error: {ex.Message}");
}

Console.WriteLine();
Console.WriteLine("[ZARI] Collector running. Intelligence loop starting in background.");
Console.WriteLine("─────────────────────────────────────────────────────────");

// ─────────────────────────────────────────────────────────────
//  Main Intelligence Loop — runs as fire-and-forget background task
//  so any crash inside it does NOT kill the process or the collector
// ─────────────────────────────────────────────────────────────
int tick = 0;

_ = Task.Run(async () =>
{
  while (!cts.Token.IsCancellationRequested)
  {
    tick++;
    try
    {
        DateTime now = DateTime.Now;

        TimeSpan interval = TimeSpan.FromSeconds(10);
        bool isGreen = false;
        try { interval = await greenMode.GetPollInterval(); isGreen = await greenMode.IsGreenModeActive(); } catch { }

        Console.WriteLine();
        SafeColor(ConsoleColor.DarkGray);
        Console.WriteLine($"[{now:HH:mm:ss}] ── Tick #{tick} ──────────────────────────────────────");
        SafeReset();

        // ── Module 3: Capture context ─────────────────────────
        var ctx = await context.CaptureUserActivity();

        // ── Score earlier predictions against what the user actually opened ──
        // Runs before the guards so blocked ticks still resolve hits/misses.
        try { await localData.UpdateOutcomes(outcomes.Observe(ctx.ActiveApplication, now)); }
        catch (Exception ex) { LogLine($"[{now:HH:mm:ss}] [Outcome] update failed: {ex.Message}"); }

        if (ctx.RunningApps.Count == 0)
        {
            Console.WriteLine($"[{now:HH:mm:ss}] No user apps detected – skipping inference.");
            await Task.Delay(interval);
            continue;  // Keep looping, collector still runs in background
        }

        Console.WriteLine($"[Context] Apps: {string.Join(", ", ctx.RunningApps)}");
        Console.WriteLine($"[Context] Active: {ctx.ActiveApplication} | WiFi: {ctx.WifiSsid}");

        // ── Save to training store ────────────────────────────
        using (var snapDb = new ZariContext())
        {
            snapDb.AppSnapshots.Add(new AppSnapshot
            {
                Timestamp   = now,
                WifiSsid    = ctx.WifiSsid,
                RunningApps = string.Join(",", ctx.RunningApps),
            });
            await snapDb.SaveChangesAsync();
        }

        // ══════════════════════════════════════════════════════
        //  FINAL INTEGRATION LOGIC
        //  (Module 1 → 2 → 6 → 4 → 5)
        // ══════════════════════════════════════════════════════

        // ── Guard 1: Green Mode ───────────────────────────────
        if (isGreen)
        {
            SafeColor(ConsoleColor.Green);
            Console.WriteLine("[GreenMode] 🌿 Active – prediction frequency reduced.");
            SafeReset();
            // Still allow prediction but at the slower interval (already set above)
            // For very strict green mode, uncomment the line below to skip entirely:
            // await Task.Delay(interval); continue;
        }

        // ── Guard 2: Prediction Scheduler ────────────────────
        bool allowed = await scheduler.IsPredictionAllowed(now);
        if (!allowed)
        {
            SafeColor(ConsoleColor.Yellow);
            Console.WriteLine("[Scheduler] 🚫 Prediction blocked by schedule – skipping.");
            SafeReset();

            // Energy saving while blocked
            if (isGreen) energy.CalculateEnergySavings(interval.TotalHours);
            LogLine($"[{now:HH:mm:ss}] BLOCKED by schedule.");

            await Task.Delay(interval);
            continue;
        }

        // ── Guard 3: Resource Safety ──────────────────────────
        if (!safety.IsSafeToExecute())
        {
            SafeColor(ConsoleColor.Red);
            Console.WriteLine("[Safety] 🛡️  System load too high – skipping prediction.");
            SafeReset();
            LogLine($"[{now:HH:mm:ss}] BLOCKED by safety guard.");

            await Task.Delay(interval);
            continue;
        }

        // ── Module 4: Run Prediction Engine ───────────────────
        engine.ReloadIfChanged();   // picks up a new model after auto-retrain
        RawContext? raw = null;
        try { raw = await BackgroundDataCollector.CaptureRawContextAsync(); }
        catch (Exception ex) { LogLine($"[{now:HH:mm:ss}] [Context] live probe failed: {ex.Message}"); }

        var prediction = engine.PredictNextApp(ctx, raw);

        if (prediction is null)
        {
            Console.WriteLine("[Engine] Not enough data for prediction yet.");
            await Task.Delay(interval);
            continue;
        }

        // ── Persist inference result + start tracking its outcome ──
        string predId = Guid.NewGuid().ToString();
        int initial   = outcomes.OnPrediction(predId, prediction.PredictedApp, ctx.ActiveApplication, now);
        await localData.SaveInferenceResult(prediction, initial, predId);
        energy.RecordPrediction(prediction.ShouldPreload);

        // ── Module 5: Execute preload if threshold met ────────
        if (prediction.ShouldPreload)
        {
            await action.ExecutePreload(prediction.PredictedApp);
        }
        else
        {
            Console.WriteLine($"[ActionEngine] 👁️  Watching '{prediction.PredictedApp}' " +
                              $"(confidence {prediction.ConfidenceScore:P1} below preload threshold).");
        }

        // ── Module 10: Energy accounting ─────────────────────
        if (isGreen) energy.CalculateEnergySavings(interval.TotalHours);

        // ── Module 7: Dashboard summary (every 5 ticks) ───────
        if (tick % 5 == 0)
        {
            await dashboard.PrintSummary();
            var (hits, misses, rate) = await localData.GetHitRate();
            Console.WriteLine(rate is double r
                ? $"[Outcome] 7-day hit rate: {r:P1} ({hits} hits / {hits + misses} scored) | model: {engine.ActiveModel}"
                : $"[Outcome] No scored predictions yet | model: {engine.ActiveModel}");
        }

        // ── Log line ──────────────────────────────────────────
        LogLine($"[{now:HH:mm:ss}] Apps: {string.Join(",", ctx.RunningApps)} | " +
                $"Pred: {prediction.PredictedApp} ({prediction.ConfidenceScore:P1}) | " +
                $"Green: {isGreen}");
    }
    catch (Exception ex)
    {
        SafeColor(ConsoleColor.Red);
        Console.WriteLine($"[ERROR] {ex.Message}");
        SafeReset();
        LogLine($"[ERROR] {ex.Message}");
    }

    try { await Task.Delay(await greenMode.GetPollInterval(), cts.Token).ConfigureAwait(false); }
    catch { await Task.Delay(TimeSpan.FromSeconds(10)); }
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
}
catch (Exception ex)
{
    string crashLog = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "zari_startup_crash.log");
    File.WriteAllText(crashLog, $"[{DateTime.Now}] CRASH:\n{ex}\n");
}