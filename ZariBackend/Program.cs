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

// ─────────────────────────────────────────────────────────────
//  Banner
// ─────────────────────────────────────────────────────────────
Console.Clear();
Console.ForegroundColor = ConsoleColor.Cyan;
Console.WriteLine("╔══════════════════════════════════════════════════════════╗");
Console.WriteLine("║          Z . A . R . I .  –  Intelligence Engine        ║");
Console.WriteLine("║       Zero-latency Application Resource Intelligence     ║");
Console.WriteLine("║                     v2.0  |  All Modules Active          ║");
Console.WriteLine("╚══════════════════════════════════════════════════════════╝");
Console.ResetColor();
Console.WriteLine();

// ─────────────────────────────────────────────────────────────
//  Bootstrap
// ─────────────────────────────────────────────────────────────

var db = new ZariContext();                 // SQLite via EF Core

// ── Module 1: Green Mode Manager ────────────────────────────
var greenMode = new GreenModeManager(db);

// ── Module 2: Prediction Scheduler ──────────────────────────
var scheduler = new PredictionScheduler(db);

// ── Module 3: Context Awareness Service ─────────────────────
var context   = new ContextAwarenessService(db);

// ── Module 4: Prediction Engine ─────────────────────────────
var engine    = new PredictionEngine();
engine.LoadModel();

// ── Module 6: Resource Safety Guard ─────────────────────────
var safety    = new ResourceSafetyGuard();

// ── Module 5: ZARI Action Engine ────────────────────────────
var action    = new ZARIActionEngine(greenMode, scheduler, safety);

// ── Module 8: Local Data Manager ────────────────────────────
var localData = new LocalDataManager(db);

// ── Module 9: Cloud Sync Manager ────────────────────────────
var cloud     = new CloudSyncManager(db, localData);

// ── Module 10: Energy Monitor ────────────────────────────────
var energy    = new EnergyMonitor();

// ── Module 7: Dashboard Manager ─────────────────────────────
var dashboard = new DashboardManager(db, safety, engine, greenMode, energy);

// ─────────────────────────────────────────────────────────────
//  Log file
// ─────────────────────────────────────────────────────────────
string logPath = Path.Combine(AppContext.BaseDirectory, "zariengine.log");
LogLine($"--- SESSION STARTED: {DateTime.Now:yyyy-MM-dd HH:mm:ss} ---");

Console.WriteLine($"[ZARI] DB  : {Path.Combine(AppContext.BaseDirectory, "zari.db")}");
Console.WriteLine($"[ZARI] Log : {logPath}");
Console.WriteLine();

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
Console.WriteLine("[ZARI] Starting main intelligence loop…");
Console.WriteLine("─────────────────────────────────────────────────────────");

// ─────────────────────────────────────────────────────────────
//  Main Intelligence Loop
// ─────────────────────────────────────────────────────────────
int tick = 0;

while (true)
{
    tick++;
    try
    {
        DateTime now = DateTime.Now;

        // ── Determine polling interval ────────────────────────
        //    Module 1: Green Mode slows the pulse.
        TimeSpan interval = await greenMode.GetPollInterval();
        bool     isGreen  = await greenMode.IsGreenModeActive();

        Console.WriteLine();
        Console.ForegroundColor = ConsoleColor.DarkGray;
        Console.WriteLine($"[{now:HH:mm:ss}] ── Tick #{tick} ──────────────────────────────────────");
        Console.ResetColor();

        // ── Module 3: Capture context ─────────────────────────
        var ctx = await context.CaptureUserActivity();

        if (ctx.RunningApps.Count == 0)
        {
            Console.WriteLine($"[{now:HH:mm:ss}] No user apps detected – skipping inference.");
            await Task.Delay(interval);
            continue;
        }

        Console.WriteLine($"[Context] Apps: {string.Join(", ", ctx.RunningApps)}");
        Console.WriteLine($"[Context] Active: {ctx.ActiveApplication} | WiFi: {ctx.WifiSsid}");

        // ── Save to training store ────────────────────────────
        db.AppSnapshots.Add(new AppSnapshot
        {
            Timestamp   = now,
            WifiSsid    = ctx.WifiSsid,
            RunningApps = string.Join(",", ctx.RunningApps),
        });
        await db.SaveChangesAsync();

        // ══════════════════════════════════════════════════════
        //  FINAL INTEGRATION LOGIC
        //  (Module 1 → 2 → 6 → 4 → 5)
        // ══════════════════════════════════════════════════════

        // ── Guard 1: Green Mode ───────────────────────────────
        if (isGreen)
        {
            Console.ForegroundColor = ConsoleColor.Green;
            Console.WriteLine("[GreenMode] 🌿 Active – prediction frequency reduced.");
            Console.ResetColor();
            // Still allow prediction but at the slower interval (already set above)
            // For very strict green mode, uncomment the line below to skip entirely:
            // await Task.Delay(interval); continue;
        }

        // ── Guard 2: Prediction Scheduler ────────────────────
        bool allowed = await scheduler.IsPredictionAllowed(now);
        if (!allowed)
        {
            Console.ForegroundColor = ConsoleColor.Yellow;
            Console.WriteLine("[Scheduler] 🚫 Prediction blocked by schedule – skipping.");
            Console.ResetColor();

            // Energy saving while blocked
            if (isGreen) energy.CalculateEnergySavings(interval.TotalHours);
            LogLine($"[{now:HH:mm:ss}] BLOCKED by schedule.");

            await Task.Delay(interval);
            continue;
        }

        // ── Guard 3: Resource Safety ──────────────────────────
        if (!safety.IsSafeToExecute())
        {
            Console.ForegroundColor = ConsoleColor.Red;
            Console.WriteLine("[Safety] 🛡️  System load too high – skipping prediction.");
            Console.ResetColor();
            LogLine($"[{now:HH:mm:ss}] BLOCKED by safety guard.");

            await Task.Delay(interval);
            continue;
        }

        // ── Module 4: Run Prediction Engine ───────────────────
        var prediction = engine.PredictNextApp(ctx);

        if (prediction is null)
        {
            Console.WriteLine("[Engine] Not enough data for prediction yet.");
            await Task.Delay(interval);
            continue;
        }

        // ── Persist inference result ──────────────────────────
        await localData.SaveInferenceResult(prediction);
        energy.RecordPrediction(prediction.ConfidenceScore >= 0.85);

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
        if (tick % 5 == 0) await dashboard.PrintSummary();

        // ── Log line ──────────────────────────────────────────
        LogLine($"[{now:HH:mm:ss}] Apps: {string.Join(",", ctx.RunningApps)} | " +
                $"Pred: {prediction.PredictedApp} ({prediction.ConfidenceScore:P1}) | " +
                $"Green: {isGreen}");
    }
    catch (Exception ex)
    {
        Console.ForegroundColor = ConsoleColor.Red;
        Console.WriteLine($"[ERROR] {ex.Message}");
        Console.ResetColor();
        LogLine($"[ERROR] {ex.Message}");
    }

    await Task.Delay(await greenMode.GetPollInterval());
}

// ─────────────────────────────────────────────────────────────
//  Helper
// ─────────────────────────────────────────────────────────────
void LogLine(string line)
{
    try { File.AppendAllText(logPath, line + Environment.NewLine); }
    catch { /* silent */ }
}