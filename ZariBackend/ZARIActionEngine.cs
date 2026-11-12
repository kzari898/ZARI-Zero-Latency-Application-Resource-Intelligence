// ============================================================
//  ZARIActionEngine.cs  –  Module 7 (ZARI Action Engine)
//  Preloads predicted apps (AppLocator finds the executable,
//  AppWarmer loads its files into the Windows file cache),
//  detects active gaming sessions, snoozes notifications,
//  and locks display brightness for optimal gaming experience.
// ============================================================

using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading.Tasks;

namespace ZariBackend
{
    public class GamingSessionState
    {
        public bool IsGameRunning { get; set; }
        public string ActiveGameName { get; set; } = string.Empty;
        public uint GameProcessId { get; set; }
        public DateTime? SessionStartTime { get; set; }
        public bool NotificationsSnoozed { get; set; }
        public bool BrightnessLocked { get; set; }
    }

    public class ZARIActionEngine
    {
        // Injected dependencies
        private readonly GreenModeManager    _greenMode;
        private readonly PredictionScheduler _scheduler;
        private readonly ResourceSafetyGuard _safety;
        private readonly AppLocator          _locator;
        private readonly AppWarmer           _warmer;

        // Last warm result per app (shown on the dashboard / logs)
        private readonly ConcurrentDictionary<string, WarmResult> _warmed = new(StringComparer.Ordinal);
        private readonly ConcurrentDictionary<string, DateTime> _notified = new(StringComparer.Ordinal);

        // Gaming state tracking
        private readonly GamingSessionState _gamingState = new();

        private readonly HeavyAppPrelauncher _prelauncher = new();

        public AppLocator Locator => _locator;

        // Gaming-mode switches (Settings, spec FR7.2).
        public bool GamingSnoozeNotifications { get; set; } = true;
        public bool GamingKeepScreenOn { get; set; } = true;

        // "RAM Managed" (spec FR2.1): bytes loaded into the file cache and RAM
        // freed by zombie cleanup, today.
        private DateTime _ramDay = DateTime.Today;
        private long _warmedBytesToday, _freedBytesToday;
        private int _zombiesToday;
        public (long WarmedBytes, long FreedBytes, int Zombies) RamManagedToday()
        {
            RollDay();
            return (_warmedBytesToday, _freedBytesToday, _zombiesToday);
        }
        private void RollDay()
        {
            if (_ramDay == DateTime.Today) return;
            _ramDay = DateTime.Today; _warmedBytesToday = 0; _freedBytesToday = 0; _zombiesToday = 0;
        }

        /// <summary>Call every tick: tracks / closes unused pre-launched IDEs.</summary>
        public void MaintainPrelaunches()
        {
            foreach (var line in _prelauncher.Maintain(DateTime.Now)) Console.WriteLine(line);
        }
        public IReadOnlyDictionary<string, WarmResult> WarmedApps => _warmed;

        [Flags]
        private enum ExecutionState : uint
        {
            ES_AWAYMODE_REQUIRED = 0x00000040,
            ES_CONTINUOUS        = 0x80000000,
            ES_DISPLAY_REQUIRED  = 0x00000002,
            ES_SYSTEM_REQUIRED   = 0x00000001
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern ExecutionState SetThreadExecutionState(ExecutionState esFlags);

        // ── Known Game Executables List (FE-3) ─────────────────────
        private static readonly HashSet<string> _knownGameExecutables = new(StringComparer.OrdinalIgnoreCase)
        {
            "steam", "steamwebhelper", "epicgameslauncher", "riotclientservices",
            "valorant", "leagueclient", "cs2", "csgo", "dota2", "minecraft",
            "minecraftlauncher", "javaw", "overwatch", "gta5", "gtav",
            "fortniteclient-win64-shipping", "genshinimpact", "r5apex",
            "destiny2", "rocketleague", "pubg", "tslgame", "cyberpunk2077",
            "eldenring", "witcher3", "fifa23", "fc24", "fc25", "forzahorizon5",
            "robloxplayerbeta", "unitycrashhandler64", "unrealengine",
            "battlenet", "ubisoftconnect", "upc", "origin", "eadesktop",
            "palworld", "hades", "hades2", "wukong", "b1", "starfield",
            "baldursgate3", "bg3", "helldivers2", "monsterhunter", "sekiro",
            "darksouls", "darksouls3", "godofwar", "spiderman", "rdr2",
            "tekken8", "streetfighter6", "mortalkombat1"
        };

        private static readonly HashSet<string> _dynamicGameNames = new(StringComparer.OrdinalIgnoreCase);

        /// <summary>Dynamically registers a discovered game from hard disk scans.</summary>
        public static void RegisterDynamicGame(string gameName)
        {
            if (string.IsNullOrWhiteSpace(gameName)) return;
            var clean = gameName.Trim().ToLowerInvariant().Replace(".exe", "");
            _dynamicGameNames.Add(clean);
            _dynamicGameNames.Add(clean.Replace(" ", "").Replace("-", "").Replace("_", ""));
        }

        public static bool IsGameProcess(string processName, string? windowTitle = null)
        {
            var raw = processName.ToLowerInvariant().Replace(".exe", "").Trim();
            var stripped = raw.Replace(" ", "").Replace("-", "").Replace("_", "");

            if (_knownGameExecutables.Contains(raw) ||
                _knownGameExecutables.Contains(stripped) ||
                _dynamicGameNames.Contains(raw) ||
                _dynamicGameNames.Contains(stripped))
            {
                return true;
            }

            foreach (var dg in _dynamicGameNames)
            {
                if (dg.Length >= 3)
                {
                    if (raw.Contains(dg) || (!string.IsNullOrEmpty(windowTitle) && windowTitle.IndexOf(dg, StringComparison.OrdinalIgnoreCase) >= 0))
                    {
                        return true;
                    }
                }
            }

            if (raw.Contains("-win64-shipping") ||
                raw.Contains("unrealengine") ||
                raw.Contains("unityplayer") ||
                raw.EndsWith("game", StringComparison.OrdinalIgnoreCase) ||
                raw.EndsWith("_game", StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }

            return false;
        }

        public ZARIActionEngine(
            GreenModeManager    greenMode,
            PredictionScheduler scheduler,
            ResourceSafetyGuard safety,
            AppLocator?         locator = null,
            AppWarmer?          warmer  = null)
        {
            _greenMode = greenMode;
            _scheduler = scheduler;
            _safety    = safety;
            _locator   = locator ?? new AppLocator();
            _warmer    = warmer  ?? new AppWarmer();
        }

        // ── Public Pre-load API (FE-1, FE-2) ─────────────────────

        /// <summary>
        /// Preloads every pick of the plan (in order), after the Green Mode,
        /// schedule and safety guards. Returns the warm results.
        /// </summary>
        public async Task<List<WarmResult>> ExecutePreloads(PreloadPlan plan, double notifyConfidence, CancellationToken ct = default,
                                                            bool prelaunchHeavyApps = false)
        {
            var results = new List<WarmResult>();
            if (plan.Picks.Count == 0) return results;

            if (await _greenMode.IsGreenModeActive())
            {
                Console.WriteLine("[ActionEngine] 🌿 Green Mode active – skipping preloads.");
                return results;
            }
            if (!await _scheduler.IsPredictionAllowed(DateTime.Now))
            {
                Console.WriteLine("[ActionEngine] 🕐 Schedule block active – skipping preloads.");
                return results;
            }

            foreach (var pick in plan.Picks)
            {
                if (ct.IsCancellationRequested) break;
                if (!_safety.IsSafeToExecute())
                {
                    Console.WriteLine($"[ActionEngine] 🛡️ System load too high – preload of '{pick.App}' cancelled.");
                    _safety.BlockIfUnsafe();
                    break;
                }
                var r = await ExecutePreload(pick.App, ct);
                results.Add(r);
                Console.WriteLine($"[ActionEngine] ⚡ [{pick.Source}, {pick.Probability:P0}] {r}");

                // Java IDEs: warm files are not enough for < 1 s; optionally pre-launch.
                if (r.Exe != null)
                {
                    string? line = await _prelauncher.MaybePrelaunchAsync(prelaunchHeavyApps, pick, r.Exe, notifyConfidence, ct);
                    if (line != null) Console.WriteLine(line);
                }

                if (r.Warmed && pick.Probability >= notifyConfidence &&
                    (!_notified.TryGetValue(pick.App, out var t) || DateTime.UtcNow - t > TimeSpan.FromMinutes(30)))
                {
                    _notified[pick.App] = DateTime.UtcNow;
                    ShowToastNotification("Z.A.R.I. Intelligence", $"⚡ {pick.App} is ready for an instant launch.");
                }
            }
            return results;
        }

        /// <summary>Preloads one app: find its executable, warm its files into the OS cache.</summary>
        public async Task<WarmResult> ExecutePreload(string appName, CancellationToken ct = default)
        {
            string app = AppName.Normalize(appName);
            string? exe = _locator.Resolve(app);
            var r = await _warmer.WarmAsync(app, exe, ct);
            if (r.Warmed || !_warmed.ContainsKey(app)) _warmed[app] = r;
            if (r.Warmed) { RollDay(); _warmedBytesToday += r.Bytes; }
            return r;
        }

        /// <summary>
        /// Fires a native Windows Toast notification alerting user that the predicted app has been preloaded.
        /// Respects Gaming Mode notification suppression.
        /// </summary>
        private void ShowToastNotification(string title, string message)
        {
            if (_gamingState.NotificationsSnoozed) return;

            Task.Run(() =>
            {
                try
                {
                    string cleanTitle = title.Replace("'", "''");
                    string cleanMsg = message.Replace("'", "''");
                    string script = "[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null; " +
                                    "$template = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02); " +
                                    "$textNodes = $template.GetElementsByTagName('text'); " +
                                    $"$textNodes.Item(0).AppendChild($template.CreateTextNode('{cleanTitle}')) | Out-Null; " +
                                    $"$textNodes.Item(1).AppendChild($template.CreateTextNode('{cleanMsg}')) | Out-Null; " +
                                    "$notifier = [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('Z.A.R.I.'); " +
                                    "$notification = [Windows.UI.Notifications.ToastNotification]::new($template); " +
                                    "$notifier.Show($notification);";

                    var psi = new ProcessStartInfo
                    {
                        FileName = "powershell.exe",
                        Arguments = $"-NoProfile -WindowStyle Hidden -Command \"{script}\"",
                        CreateNoWindow = true,
                        UseShellExecute = false
                    };
                    using var proc = Process.Start(psi);
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"[ActionEngine] Toast notification warning: {ex.Message}");
                }
            });
        }

        // ── Gaming Detection & Game Booster API (FE-3, FE-4) ──────

        /// <summary>
        /// Scan running processes to detect if any known gaming application is active.
        /// When detected, automatically applies Gaming Mode optimization.
        /// </summary>
        public GamingSessionState CheckAndApplyGamingOptimization()
        {
            var processes = Process.GetProcesses();
            Process? activeGame = null;

            foreach (var proc in processes)
            {
                try
                {
                    if (IsGameProcess(proc.ProcessName, proc.MainWindowTitle))
                    {
                        activeGame = proc;
                        break;
                    }
                }
                catch { /* Access denied – skip */ }
            }

            if (activeGame != null)
            {
                if (!_gamingState.IsGameRunning)
                {
                    // Game just launched!
                    _gamingState.IsGameRunning = true;
                    _gamingState.ActiveGameName = activeGame.ProcessName;
                    _gamingState.GameProcessId = (uint)activeGame.Id;
                    _gamingState.SessionStartTime = DateTime.Now;

                    // FE-4: Auto-snooze notifications and lock brightness
                    EnableGamingModeBooster(_gamingState.ActiveGameName);
                }
            }
            else
            {
                if (_gamingState.IsGameRunning)
                {
                    // Game closed
                    Console.WriteLine($"[ActionEngine] 🎮 Game exited: {_gamingState.ActiveGameName}. Restoring normal system mode.");
                    DisableGamingModeBooster();
                    _gamingState.IsGameRunning = false;
                    _gamingState.ActiveGameName = string.Empty;
                    _gamingState.GameProcessId = 0;
                    _gamingState.SessionStartTime = null;
                }
            }

            return _gamingState;
        }

        public GamingSessionState GetGamingState() => _gamingState;

        private void EnableGamingModeBooster(string gameName)
        {
            Console.WriteLine($"[ActionEngine] 🎮 GAMING DETECTED: '{gameName}'. Activating ZARI Game Booster!");

            // 1. Keep the screen on: no dimming or sleep while the game runs (switchable).
            if (GamingKeepScreenOn)
            {
                try
                {
                    SetThreadExecutionState(ExecutionState.ES_CONTINUOUS | ExecutionState.ES_DISPLAY_REQUIRED | ExecutionState.ES_SYSTEM_REQUIRED);
                    _gamingState.BrightnessLocked = true;
                    Console.WriteLine("[ActionEngine] 💡 Screen kept on (no dimming / sleep) during the game.");
                }
                catch (Exception ex) { Console.WriteLine($"[ActionEngine] Keep-screen-on warning: {ex.Message}"); }
            }

            // 2. Snooze ZARI's own notifications during the game (switchable). Windows
            //    Focus Assist has no public API, so other apps' toasts are not affected.
            _gamingState.NotificationsSnoozed = GamingSnoozeNotifications;
            if (GamingSnoozeNotifications) Console.WriteLine("[ActionEngine] 🔕 ZARI notifications snoozed during the game.");

            // 3. Trim memory of non-gaming background apps
            ManageAppState(PinnedApps);
        }

        private void DisableGamingModeBooster()
        {
            try
            {
                SetThreadExecutionState(ExecutionState.ES_CONTINUOUS);
                _gamingState.BrightnessLocked = false;
                _gamingState.NotificationsSnoozed = false;
                Console.WriteLine("[ActionEngine] 🔄 Gaming mode booster disengaged. Normal power state restored.");
            }
            catch { /* silent */ }
        }

        // ── Memory Management (Module 5 FE-2) ─────────────────────

        private static readonly HashSet<string> _criticalSystemProcesses = new(StringComparer.OrdinalIgnoreCase)
        {
            "system", "idle", "registry", "smss", "csrss", "wininit", "services",
            "lsass", "svchost", "fontdrvhost", "winlogon", "dwm", "explorer",
            "taskmgr", "code", "devenv", "flutter", "dart", "zari", "zaribackend"
        };

        /// <summary>
        /// Manage running app states – kills zombie processes,
        /// protecting system-critical and pinned applications.
        /// </summary>
        /// <summary>User-pinned apps (Settings); never terminated as zombies (spec FR2.3).</summary>
        public IReadOnlyList<string> PinnedApps { get; set; } = Array.Empty<string>();

        public void ManageAppState(IEnumerable<string>? pinnedApps = null)
        {
            Console.WriteLine("[ActionEngine] 🔧 Managing app states…");

            // Match both the process name and its canonical name ("Code" / "vs code").
            var pinnedSet = new HashSet<string>((pinnedApps ?? PinnedApps).Select(AppName.Normalize), StringComparer.OrdinalIgnoreCase);
            var processes = Process.GetProcesses();
            int zombiesKilled = 0;

            foreach (var proc in processes)
            {
                try
                {
                    var name = proc.ProcessName;

                    // Exclude critical OS services and pinned user apps
                    if (_criticalSystemProcesses.Contains(name) || pinnedSet.Contains(AppName.Normalize(name)))
                    {
                        continue;
                    }

                    // Zombie: has not exited, non-responsive, and very low memory
                    if (!proc.HasExited && proc.Responding == false
                        && proc.WorkingSet64 < 1024 * 1024) // < 1 MB
                    {
                        long ws = proc.WorkingSet64;
                        proc.Kill();
                        zombiesKilled++;
                        RollDay(); _zombiesToday++; _freedBytesToday += ws;
                        Console.WriteLine($"[ActionEngine] 🪲 Killed zombie: {proc.ProcessName} (PID {proc.Id})");
                    }
                }
                catch { /* permission denied – skip */ }
            }

            Console.WriteLine($"[ActionEngine] App state managed – {zombiesKilled} zombie(s) terminated.");
        }
    }
}
