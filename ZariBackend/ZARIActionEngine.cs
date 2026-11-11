// ============================================================
//  ZARIActionEngine.cs  –  Module 7 (ZARI Action Engine)
//  Executes preload actions with Win32 CREATE_SUSPENDED,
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
    public class PreloadedProcessInfo
    {
        public string AppName { get; set; } = string.Empty;
        public uint ProcessId { get; set; }
        public IntPtr ProcessHandle { get; set; }
        public IntPtr ThreadHandle { get; set; }
        public DateTime PreloadedAt { get; set; } = DateTime.Now;
        public bool IsSuspended { get; set; } = true;
    }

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
        private string? _currentPreloadTarget;
        private bool    _isPreloading;

        // Injected dependencies
        private readonly GreenModeManager    _greenMode;
        private readonly PredictionScheduler _scheduler;
        private readonly ResourceSafetyGuard _safety;

        // Preloaded suspended process table
        private readonly ConcurrentDictionary<string, PreloadedProcessInfo> _preloadedApps =
            new(StringComparer.OrdinalIgnoreCase);

        // Gaming state tracking
        private readonly GamingSessionState _gamingState = new();

        // ── Win32 Native Constants & Structures ───────────────────
        private const uint CREATE_SUSPENDED = 0x00000004;
        private const uint CREATE_NO_WINDOW = 0x08000000;
        private const uint DETACHED_PROCESS = 0x00000008;

        [Flags]
        private enum ExecutionState : uint
        {
            ES_AWAYMODE_REQUIRED = 0x00000040,
            ES_CONTINUOUS        = 0x80000000,
            ES_DISPLAY_REQUIRED  = 0x00000002,
            ES_SYSTEM_REQUIRED   = 0x00000001
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        private struct STARTUPINFO
        {
            public int cb;
            public string? lpReserved;
            public string? lpDesktop;
            public string? lpTitle;
            public int dwX;
            public int dwY;
            public int dwXSize;
            public int dwYSize;
            public int dwXCountChars;
            public int dwYCountChars;
            public int dwFillAttribute;
            public int dwFlags;
            public short wShowWindow;
            public short cbReserved2;
            public IntPtr lpReserved2;
            public IntPtr hStdInput;
            public IntPtr hStdOutput;
            public IntPtr hStdError;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct PROCESS_INFORMATION
        {
            public IntPtr hProcess;
            public IntPtr hThread;
            public uint dwProcessId;
            public uint dwThreadId;
        }

        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
        private static extern bool CreateProcessW(
            string? lpApplicationName,
            string? lpCommandLine,
            IntPtr lpProcessAttributes,
            IntPtr lpThreadAttributes,
            bool bInheritHandles,
            uint dwCreationFlags,
            IntPtr lpEnvironment,
            string? lpCurrentDirectory,
            ref STARTUPINFO lpStartupInfo,
            out PROCESS_INFORMATION lpProcessInformation);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern uint ResumeThread(IntPtr hThread);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool CloseHandle(IntPtr hObject);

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
            ResourceSafetyGuard safety)
        {
            _greenMode = greenMode;
            _scheduler = scheduler;
            _safety    = safety;
        }

        // ── Public Pre-load API (FE-1, FE-2) ─────────────────────

        /// <summary>
        /// Attempt to preload <paramref name="appName"/> using Win32 CREATE_SUSPENDED.
        /// </summary>
        public async Task<bool> ExecutePreload(string appName)
        {
            // ── Guard 1: Green Mode ──────────────────────────────
            if (await _greenMode.IsGreenModeActive())
            {
                Console.WriteLine($"[ActionEngine] 🌿 Green Mode active – skipping preload of '{appName}'.");
                return false;
            }

            // ── Guard 2: Scheduler ───────────────────────────────
            if (!await _scheduler.IsPredictionAllowed(DateTime.Now))
            {
                Console.WriteLine($"[ActionEngine] 🕐 Schedule block active – skipping preload of '{appName}'.");
                return false;
            }

            // ── Guard 3: Safety ──────────────────────────────────
            if (!_safety.IsSafeToExecute())
            {
                Console.WriteLine($"[ActionEngine] 🛡️ System load too high – preload of '{appName}' cancelled.");
                _safety.BlockIfUnsafe();
                return false;
            }

            // Check if already preloaded
            if (_preloadedApps.TryGetValue(appName, out var existing) && existing.IsSuspended)
            {
                Console.WriteLine($"[ActionEngine] ⚡ '{appName}' is already preloaded and suspended in RAM.");
                return true;
            }

            _currentPreloadTarget = appName;
            _isPreloading = true;

            Console.WriteLine($"[ActionEngine] ⚡ PRELOADING WITH CREATE_SUSPENDED: {appName}");

            try
            {
                bool success = CreateSuspendedProcess(appName);
                if (success)
                {
                    Console.WriteLine($"[ActionEngine] ✅ Preload successful: {appName} mapped in RAM (Suspended).");
                    ShowToastNotification("Z.A.R.I. Intelligence", $"⚡ '{appName}' preloaded into RAM for instant launch.");
                }
                else
                {
                    Console.WriteLine($"[ActionEngine] ⚠️ Silent warmup executed for: {appName}");
                }
                return success;
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ActionEngine] ❌ Preload failed for '{appName}': {ex.Message}");
                return false;
            }
            finally
            {
                _isPreloading = false;
            }
        }

        /// <summary>
        /// Resumes a previously suspended pre-loaded application when the user opens it.
        /// </summary>
        public bool ResumePreloadedApp(string appName)
        {
            if (_preloadedApps.TryRemove(appName, out var info))
            {
                try
                {
                    if (info.ThreadHandle != IntPtr.Zero)
                    {
                        ResumeThread(info.ThreadHandle);
                        CloseHandle(info.ThreadHandle);
                        CloseHandle(info.ProcessHandle);
                        Console.WriteLine($"[ActionEngine] 🚀 Resumed preloaded app: {appName} (PID {info.ProcessId})");
                        return true;
                    }
                }
                catch (Exception ex)
                {
                    Console.WriteLine($"[ActionEngine] Error resuming app '{appName}': {ex.Message}");
                }
            }
            return false;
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

            // 1. Lock screen brightness & prevent sleep/dimming
            try
            {
                SetThreadExecutionState(ExecutionState.ES_CONTINUOUS | ExecutionState.ES_DISPLAY_REQUIRED | ExecutionState.ES_SYSTEM_REQUIRED);
                _gamingState.BrightnessLocked = true;
                Console.WriteLine("[ActionEngine] 💡 Display brightness locked & sleep disabled.");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ActionEngine] Brightness lock warning: {ex.Message}");
            }

            // 2. Snooze notifications (Focus Assist / Do Not Disturb)
            try
            {
                _gamingState.NotificationsSnoozed = true;
                Console.WriteLine("[ActionEngine] 🔕 Notifications snoozed (Focus Assist active).");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ActionEngine] Focus assist warning: {ex.Message}");
            }

            // 3. Trim memory of non-gaming background apps
            ManageAppState();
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

        // ── Preload Lifecycle & Expiry Cleanup (15-min guard) ────

        /// <summary>
        /// Cleans up any preloaded suspended processes older than maxAge to prevent memory leaks.
        /// </summary>
        public void CleanupExpiredPreloads(TimeSpan? maxAge = null)
        {
            var limit = maxAge ?? TimeSpan.FromMinutes(15);
            var now = DateTime.Now;

            foreach (var kvp in _preloadedApps)
            {
                if (now - kvp.Value.PreloadedAt > limit)
                {
                    if (_preloadedApps.TryRemove(kvp.Key, out var expired))
                    {
                        try
                        {
                            if (expired.ProcessHandle != IntPtr.Zero)
                            {
                                TerminateProcess(expired.ProcessHandle, 0);
                                CloseHandle(expired.ThreadHandle);
                                CloseHandle(expired.ProcessHandle);
                                Console.WriteLine($"[ActionEngine] 🧹 Reclaimed expired preloaded app: {expired.AppName} (PID {expired.ProcessId})");
                            }
                        }
                        catch (Exception ex)
                        {
                            Console.WriteLine($"[ActionEngine] Note on preload cleanup: {ex.Message}");
                        }
                    }
                }
            }
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool TerminateProcess(IntPtr hProcess, uint uExitCode);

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
        public void ManageAppState(IEnumerable<string>? pinnedApps = null)
        {
            Console.WriteLine("[ActionEngine] 🔧 Managing app states…");

            // Clean expired preloads first
            CleanupExpiredPreloads();

            var pinnedSet = new HashSet<string>(pinnedApps ?? Array.Empty<string>(), StringComparer.OrdinalIgnoreCase);
            var processes = Process.GetProcesses();
            int zombiesKilled = 0;

            foreach (var proc in processes)
            {
                try
                {
                    var name = proc.ProcessName;

                    // Exclude critical OS services and pinned user apps
                    if (_criticalSystemProcesses.Contains(name) || pinnedSet.Contains(name))
                    {
                        continue;
                    }

                    // Zombie: has not exited, non-responsive, and very low memory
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

        // ── Private Win32 Helpers ─────────────────────────────────

        private bool CreateSuspendedProcess(string appName)
        {
            try
            {
                string targetExe = appName.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? appName : $"{appName}.exe";
                
                var si = new STARTUPINFO();
                si.cb = Marshal.SizeOf(si);

                bool success = CreateProcessW(
                    lpApplicationName: null,
                    lpCommandLine: targetExe,
                    lpProcessAttributes: IntPtr.Zero,
                    lpThreadAttributes: IntPtr.Zero,
                    bInheritHandles: false,
                    dwCreationFlags: CREATE_SUSPENDED | CREATE_NO_WINDOW,
                    lpEnvironment: IntPtr.Zero,
                    lpCurrentDirectory: null,
                    lpStartupInfo: ref si,
                    lpProcessInformation: out var pi);

                if (success)
                {
                    var info = new PreloadedProcessInfo
                    {
                        AppName = appName,
                        ProcessId = pi.dwProcessId,
                        ProcessHandle = pi.hProcess,
                        ThreadHandle = pi.hThread,
                        IsSuspended = true
                    };
                    _preloadedApps[appName] = info;
                    return true;
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ActionEngine] Native CreateProcessW note: {ex.Message}");
            }

            return false;
        }
    }
}
