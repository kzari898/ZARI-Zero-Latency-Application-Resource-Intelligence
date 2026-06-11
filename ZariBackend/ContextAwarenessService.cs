// ============================================================
//  ContextAwarenessService.cs  –  Module 3
//  Continuously monitors active user applications and system
//  state, stores snapshots in SQLite, and provides the latest
//  context to the PredictionEngine.
// ============================================================

using System.Diagnostics;
using System.Net.NetworkInformation;

namespace ZariBackend
{
    public class UserActivityContext
    {
        public DateTime  Timestamp        { get; set; }
        public string    ActiveApplication { get; set; } = string.Empty;
        public string    SystemState      { get; set; } = string.Empty;
        public string    WifiSsid         { get; set; } = string.Empty;
        public List<string> RunningApps   { get; set; } = new();
    }

    public class ContextAwarenessService
    {
        private readonly ZariContext _db;
        private UserActivityContext? _currentContext;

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
        };

        public ContextAwarenessService(ZariContext db)
        {
            _db = db;
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>
        /// Capture a fresh snapshot of user activity, persist it,
        /// and return it for immediate use.
        /// </summary>
        public async Task<UserActivityContext> CaptureUserActivity()
        {
            var ctx = BuildContext();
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
                var log = new ContextLog
                {
                    Timestamp       = ctx.Timestamp,
                    TriggerType     = "auto",
                    WifiSsid        = ctx.WifiSsid,
                    ActiveApp       = ctx.ActiveApplication,
                    SystemState     = ctx.SystemState,
                    RunningApps     = string.Join(",", ctx.RunningApps),
                };
                _db.ContextLogs.Add(log);
                await _db.SaveChangesAsync();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[Context] Store error: {ex.Message}");
            }
        }

        // ── Private helpers ──────────────────────────────────────

        private UserActivityContext BuildContext()
        {
            var now  = DateTime.Now;
            var apps = GetUserApps();
            var wifi = GetWifiName();
            var top  = GetTopForegroundApp();

            return new UserActivityContext
            {
                Timestamp         = now,
                ActiveApplication = top,
                SystemState       = $"Apps:{apps.Count} WiFi:{wifi}",
                WifiSsid          = wifi,
                RunningApps       = apps,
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
                .Select(p => p.ProcessName)
                .Distinct(StringComparer.OrdinalIgnoreCase)
                .OrderBy(n => n)
                .ToList();
        }

        private static string GetTopForegroundApp()
        {
            // Best-effort: return the process with the longest non-empty window title
            return Process.GetProcesses()
                .Where(p =>
                {
                    try { return !string.IsNullOrWhiteSpace(p.MainWindowTitle) && !_denyList.Contains(p.ProcessName); }
                    catch { return false; }
                })
                .OrderByDescending(p => p.MainWindowTitle?.Length ?? 0)
                .Select(p => p.ProcessName)
                .FirstOrDefault() ?? "Unknown";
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
    }
}
