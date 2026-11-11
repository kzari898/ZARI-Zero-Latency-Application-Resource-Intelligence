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

            // Check headphone trigger state transition
            if (ctx.IsHeadphoneConnected != _lastHeadphoneState)
            {
                _lastHeadphoneState = ctx.IsHeadphoneConnected;
                ctx.TriggerType = ctx.IsHeadphoneConnected ? "headphone_connected" : "headphone_disconnected";
                Console.WriteLine($"[ContextService] 🎧 Audio trigger detected: {ctx.TriggerType}");
            }

            _currentContext = ctx;
            await StoreContextData(ctx);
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
            var hp   = DetectHeadphoneOrAudio();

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

        private static bool DetectHeadphoneOrAudio()
        {
            // Detect active audio output device (Bluetooth headphones / audio endpoint)
            try
            {
                var procs = Process.GetProcessesByName("audiodg");
                return procs.Length > 0;
            }
            catch { return false; }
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

        private static string GetTopForegroundApp()
        {
            // Best-effort: return the process with the longest non-empty window title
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
