// ============================================================
//  ContextAwarenessService.cs  –  Module 3 (Context Awareness Service)
//  Continuously monitors active user applications and system state,
//  listens for native system triggers (Boot, Screen Unlock, Audio Jack),
//  stores snapshots in SQLite, and feeds the PredictionEngine.
// ============================================================

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Net.NetworkInformation;
using System.Threading.Tasks;
using Microsoft.Win32;

namespace ZariBackend
{
    public class UserActivityContext
    {
        public DateTime     Timestamp         { get; set; } = DateTime.Now;
        public string       TriggerType       { get; set; } = "auto";
        public string       ActiveApplication { get; set; } = string.Empty;
        public string       SystemState       { get; set; } = string.Empty;
        public string       WifiSsid          { get; set; } = string.Empty;
        public bool         IsHeadphoneConnected { get; set; }
        public List<string> RunningApps       { get; set; } = new();
    }

    public class ContextAwarenessService : IDisposable
    {
        private readonly ZariContext _db;
        private UserActivityContext? _currentContext;
        private bool _isDisposed;
        private bool _lastHeadphoneState;
        private string? _lastAudioId;
        private DateTime _lastStored = DateTime.MinValue;

        // Trigger switches (Settings, spec FR3.1). A disabled trigger is ignored completely.
        public bool TriggerBootEnabled   { get; set; } = true;
        public bool TriggerUnlockEnabled { get; set; } = true;
        public bool TriggerAudioEnabled  { get; set; } = true;

        /// <summary>Current default audio output device (null if unknown).</summary>
        public AudioDevice? CurrentAudio { get; private set; }

        // ── Process deny-list (system / OS internals) ────────────
        private static readonly HashSet<string> _denyList =
            new(StringComparer.OrdinalIgnoreCase)
        {
            "ApplicationFrameHost","SystemSettings","TextInputHost",
            "LockApp","ShellExperienceHost","SearchHost",
            "StartMenuExperienceHost","RuntimeBroker","SpeechRuntime",
            "SecurityHealthSystray","UserOOBEBroker","SettingsSyncHost",
            "PeopleExperienceHost","PhoneExperienceHost","XboxPcApp",
            "GameBar","GameBarFTServer","HxOutlook","HxTsr",
            "dllhost","conhost","svchost","csrss","dwm","lsass",
            "services","wininit","winlogon","explorer","sihost",
            "taskhostw","ctfmon","fontdrvhost","MicrosoftEdgeUpdate",
            "MsMpEng","NisSrv","spoolsv","CompatTelRunner",
            "WUDFHost","WmiPrvSE",
            // Command shells, terminals, internal CLIs, runtime engines
            "cmd","powershell","pwsh","WindowsTerminal","wt",
            "conhost","wscript","cscript","bash","wsl","wslhost",
            "dart","flutter","MSBuild","dotnet","VBCSCompiler","OpenConsole",
            // Internal background web renderers / notification root hosts
            "msedgewebview2","msedgewebview","webview2","microsoftedgewebview2",
            "WhatsApp.Root",
        };

        public ContextAwarenessService(ZariContext db)
        {
            _db = db;
            InitializeSystemTriggers();
        }

        // ── System Triggers Registration (FE-1) ───────────────────

        private void InitializeSystemTriggers()
        {
            try
            {
                // Register Windows Screen Lock/Unlock listener
                SystemEvents.SessionSwitch += OnSessionSwitch;
                Console.WriteLine("[ContextService] 🔌 Registered Win32 SessionSwitch listener (Screen Unlock hook).");

                // Capture instantaneous Boot trigger
                Task.Run(async () =>
                {
                    await Task.Delay(1000); // Wait for subsystem warmup
                    if (!TriggerBootEnabled) return;
                    await CaptureUserActivity(triggerType: "boot");
                    Console.WriteLine("[ContextService] 🚀 Captured initial BOOT context trigger.");
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ContextService] Trigger initialization note: {ex.Message}");
            }
        }

        private async void OnSessionSwitch(object sender, SessionSwitchEventArgs e)
        {
            try
            {
                if (!TriggerUnlockEnabled) return;
                if (e.Reason == SessionSwitchReason.SessionUnlock)
                {
                    Console.WriteLine("[ContextService] 🔓 TRIGGER DETECTED: Windows Screen Unlock!");
                    await CaptureUserActivity(triggerType: "unlock");
                }
                else if (e.Reason == SessionSwitchReason.SessionLock)
                {
                    Console.WriteLine("[ContextService] 🔒 TRIGGER DETECTED: Windows Screen Lock.");
                    await CaptureUserActivity(triggerType: "lock");
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[ContextService] SessionSwitch handler error: {ex.Message}");
            }
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>
        /// Capture a fresh snapshot of user activity with a specified trigger type,
        /// persist it to SQLite, and return it for immediate use.
        /// </summary>
        public async Task<UserActivityContext> CaptureUserActivity(string triggerType = "auto")
        {
            var ctx = BuildContext(triggerType);

            // Audio trigger: the default output device changed (headphones in / out).
            if (TriggerAudioEnabled && CurrentAudio is { } audio)
            {
                if (_lastAudioId != null && audio.Id != _lastAudioId)
                {
                    ctx.TriggerType = audio.LooksLikeHeadphones ? "headphone_connected"
                                    : _lastHeadphoneState ? "headphone_disconnected"
                                    : "audio_device_changed";
                    Console.WriteLine($"[ContextService] 🎧 Audio trigger: {ctx.TriggerType} ({audio.Name})");
                }
                _lastAudioId = audio.Id;
                _lastHeadphoneState = ctx.IsHeadphoneConnected;
            }

            _currentContext = ctx;
            // The live log (FR3.3) gets every trigger, and ordinary ticks at most every 30 s
            // (the loop now runs every 3 s; writing each tick would bloat the database).
            if (ctx.TriggerType != "auto" || DateTime.Now - _lastStored > TimeSpan.FromSeconds(30))
            {
                _lastStored = DateTime.Now;
                await StoreContextData(ctx);
            }
            return ctx;
        }

        /// <summary>Returns the most recently captured context (null if none yet).</summary>
        public UserActivityContext? GetCurrentContext() => _currentContext;

        /// <summary>Persist a context snapshot to the context_logs table.</summary>
        public async Task StoreContextData(UserActivityContext ctx)
        {
            try
            {
                using var db = new ZariContext();
                var log = new ContextLog
                {
                    Timestamp       = ctx.Timestamp,
                    TriggerType     = ctx.TriggerType,
                    WifiSsid        = ctx.WifiSsid,
                    ActiveApp       = ctx.ActiveApplication,
                    SystemState     = ctx.SystemState,
                    RunningApps     = string.Join(",", ctx.RunningApps),
                };
                db.ContextLogs.Add(log);
                await db.SaveChangesAsync();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[Context] Store error: {ex.Message}");
            }
        }

        // ── Private helpers ──────────────────────────────────────

        private UserActivityContext BuildContext(string triggerType)
        {
            var now  = DateTime.Now;
            var apps = GetUserApps();
            var wifi = GetWifiName();
            var top  = GetTopForegroundApp();
            CurrentAudio = AudioEndpoint.Current();
            var hp   = CurrentAudio?.LooksLikeHeadphones ?? false;

            return new UserActivityContext
            {
                Timestamp            = now,
                TriggerType          = triggerType,
                ActiveApplication    = top,
                SystemState          = $"Apps:{apps.Count} WiFi:{wifi} Trigger:{triggerType}",
                WifiSsid             = wifi,
                IsHeadphoneConnected = hp,
                RunningApps          = apps,
            };
        }

        private static List<string> GetUserApps()
        {
            return Process.GetProcesses()
                .Where(p =>
                {
                    try
                    {
                        if (string.IsNullOrWhiteSpace(p.MainWindowTitle)) return false;
                        if (_denyList.Contains(p.ProcessName))            return false;
                        if (p.ProcessName.EndsWith("Host",   StringComparison.OrdinalIgnoreCase)) return false;
                        if (p.ProcessName.EndsWith("Broker", StringComparison.OrdinalIgnoreCase)) return false;
                        return true;
                    }
                    catch { return false; }
                })
                .Select(p => BackgroundDataCollector.GetFriendlyAppName(p.ProcessName, p))
                .Where(n => !string.IsNullOrWhiteSpace(n))
                .Distinct(StringComparer.OrdinalIgnoreCase)
                .OrderBy(n => n)
                .ToList();
        }

        [System.Runtime.InteropServices.DllImport("user32.dll")]
        private static extern IntPtr GetForegroundWindow();

        [System.Runtime.InteropServices.DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);

        private static string GetTopForegroundApp()
        {
            // The window the user is actually using (hit/miss scoring depends on this).
            try
            {
                var h = GetForegroundWindow();
                if (h != IntPtr.Zero && GetWindowThreadProcessId(h, out uint pid) != 0 && pid != 0)
                {
                    using var fg = Process.GetProcessById((int)pid);
                    if (!_denyList.Contains(fg.ProcessName))
                        return BackgroundDataCollector.GetFriendlyAppName(fg.ProcessName, fg);
                }
            }
            catch { /* fall back below */ }

            // Fallback: the process with the longest non-empty window title
            var proc = Process.GetProcesses()
                .Where(p =>
                {
                    try { return !string.IsNullOrWhiteSpace(p.MainWindowTitle) && !_denyList.Contains(p.ProcessName); }
                    catch { return false; }
                })
                .OrderByDescending(p => p.MainWindowTitle?.Length ?? 0)
                .FirstOrDefault();

            return proc != null ? BackgroundDataCollector.GetFriendlyAppName(proc.ProcessName, proc) : "Unknown";
        }

        private static string GetWifiName()
        {
            try
            {
                foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
                {
                    if (ni.OperationalStatus  == OperationalStatus.Up &&
                        ni.NetworkInterfaceType != NetworkInterfaceType.Loopback)
                        return ni.Name;
                }
            }
            catch { /* silent */ }
            return "Disconnected";
        }

        public void Dispose()
        {
            if (!_isDisposed)
            {
                try
                {
                    SystemEvents.SessionSwitch -= OnSessionSwitch;
                }
                catch { }
                _isDisposed = true;
            }
        }
    }
}
