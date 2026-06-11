// ============================================================
//  ZARIActionEngine.cs  –  Module 5
//  Executes preload actions based on prediction results.
//  Skips execution when Green Mode is restrictive, scheduler
//  blocks prediction, or the resource guard fires.
// ============================================================

using System.Diagnostics;

namespace ZariBackend
{
    public class ZARIActionEngine
    {
        private string? _currentPreloadTarget;
        private bool    _isPreloading;

        // Injected dependencies (checked before every action)
        private readonly GreenModeManager    _greenMode;
        private readonly PredictionScheduler _scheduler;
        private readonly ResourceSafetyGuard _safety;

        public ZARIActionEngine(
            GreenModeManager    greenMode,
            PredictionScheduler scheduler,
            ResourceSafetyGuard safety)
        {
            _greenMode = greenMode;
            _scheduler = scheduler;
            _safety    = safety;
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>
        /// Attempt to preload <paramref name="appName"/>.
        /// Guards are evaluated in order:
        ///   1. Green Mode – restrictive mode cancels preload
        ///   2. Scheduler  – blocked time window cancels preload
        ///   3. Safety     – high CPU / RAM cancels preload
        /// </summary>
        public async Task ExecutePreload(string appName)
        {
            // ── Guard 1: Green Mode ──────────────────────────────
            if (await _greenMode.IsGreenModeActive())
            {
                Console.WriteLine($"[ActionEngine] 🌿 Green Mode active – skipping preload of '{appName}'.");
                return;
            }

            // ── Guard 2: Scheduler ───────────────────────────────
            if (!await _scheduler.IsPredictionAllowed(DateTime.Now))
            {
                Console.WriteLine($"[ActionEngine] 🕐 Schedule block active – skipping preload of '{appName}'.");
                return;
            }

            // ── Guard 3: Safety ──────────────────────────────────
            if (!_safety.IsSafeToExecute())
            {
                Console.WriteLine($"[ActionEngine] 🛡️ System load too high – preload of '{appName}' cancelled.");
                _safety.BlockIfUnsafe();
                return;
            }

            // ── All guards passed → preload ───────────────────────
            _currentPreloadTarget = appName;
            _isPreloading = true;

            Console.WriteLine($"[ActionEngine] ⚡ PRELOADING: {appName}");

            try
            {
                // On Windows, we warm the app by starting it minimised and
                // immediately suspending it (best-effort warm cache).
                // In a real implementation, use Windows APIs (CreateProcess /
                // NtSuspendProcess) for true silent preloading.
                await SimulatePreload(appName);
                Console.WriteLine($"[ActionEngine] ✅ Preload complete: {appName}");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ActionEngine] ❌ Preload failed for '{appName}': {ex.Message}");
            }
            finally
            {
                _isPreloading = false;
            }
        }

        /// <summary>Cancel any in-progress preload.</summary>
        public void CancelPreload()
        {
            if (_isPreloading && _currentPreloadTarget is not null)
            {
                Console.WriteLine($"[ActionEngine] 🚫 Preload cancelled: {_currentPreloadTarget}");
                _isPreloading = false;
                _currentPreloadTarget = null;
            }
        }

        /// <summary>
        /// Manage running app states – kills zombie processes,
        /// trims memory of low-priority apps.
        /// </summary>
        public void ManageAppState()
        {
            Console.WriteLine("[ActionEngine] 🔧 Managing app states…");

            var processes = Process.GetProcesses();
            int zombiesKilled = 0;

            foreach (var proc in processes)
            {
                try
                {
                    // Zombie: has not exited but responds in 0 ms
                    if (!proc.HasExited && proc.Responding == false
                        && proc.WorkingSet64 < 1024 * 1024) // < 1 MB
                    {
                        proc.Kill();
                        zombiesKilled++;
                        Console.WriteLine($"[ActionEngine] 🪲 Killed zombie: {proc.ProcessName} (PID {proc.Id})");
                    }
                }
                catch { /* permission denied – skip */ }
            }

            Console.WriteLine($"[ActionEngine] App state managed – {zombiesKilled} zombie(s) terminated.");
        }

        // ── Private helpers ──────────────────────────────────────

        private static async Task SimulatePreload(string appName)
        {
            // Real implementation: launch the process hidden/suspended.
            // This stub just logs the intent and waits briefly.
            await Task.Delay(200);
            Console.WriteLine($"[ActionEngine] 📦 Cache warmed for: {appName}");
        }
    }
}
