fnm env --use-on-cd --shell powershell | Out-String | Invoke-Expression





using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Microsoft.Win32;

namespace ZariBackend
{
    /// <summary>
    /// Final Behavioral Output Data Product (Replaces raw multi-variable context vectors).
    /// </summary>
    public class UserBehaviorData
    {
        public DateTime ObservedAt          { get; set; } = DateTime.Now;

        // 1. Inferred High-Level Behavior (e.g., "Deep_Coding", "Media_Consumption", "Research_Reading", "Idle_Away")
        public string   BehavioralState     { get; set; } = "General_Usage";

        // 2. Sequential Workflow Pattern (e.g., "Browser -> VSCode (Focus Workflow)")
        public string   WorkflowTransition  { get; set; } = string.Empty;

        // 3. Engagement & Attention Metric (e.g., "Sustained_Focus", "Rapid_Multitasking", "Passive_Idle")
        public string   EngagementPattern   { get; set; } = "Active";

        // 4. Contextual Habit Signature (e.g., "Morning_Work_Routine", "Night_Audio_Leisure")
        public string   HabitSignature      { get; set; } = string.Empty;

        // 5. Continuous Dwell Duration in current behavior (in seconds)
        public double   BehaviorDurationSec { get; set; }

        // 6. Behavioral Confidence Score (0.0 to 1.0)
        public double   Confidence          { get; set; }
    }

    public class ContextAwarenessService : IDisposable
    {
        private readonly ZariContext _db;
        private UserBehaviorData? _currentBehavior;
        private bool _isDisposed;

        // Internal state trackers for behavioral inference (never exposed as raw vectors)
        private string _previousApp = string.Empty;
        private string _currentApp = string.Empty;
        private DateTime _appEnteredAt = DateTime.Now;
        private readonly Queue<DateTime> _recentSwitchTimestamps = new();
        private string? _lastAudioId;
        private bool _lastHeadphoneState;
        private DateTime _lastStored = DateTime.MinValue;

        public bool TriggerBootEnabled   { get; set; } = true;
        public bool TriggerUnlockEnabled { get; set; } = true;
        public bool TriggerAudioEnabled  { get; set; } = true;
        public AudioDevice? CurrentAudio { get; private set; }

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
            "cmd","powershell","pwsh","WindowsTerminal","wt",
            "wscript","cscript","bash","wsl","wslhost",
            "dart","flutter","MSBuild","dotnet","VBCSCompiler","OpenConsole",
            "msedgewebview2","msedgewebview","webview2","microsoftedgewebview2",
            "WhatsApp.Root",
        };

        public ContextAwarenessService(ZariContext db)
        {
            _db = db;
            InitializeSystemTriggers();
        }

        // ── System Triggers Registration ──────────────────────────

        private void InitializeSystemTriggers()
        {
            try
            {
                SystemEvents.SessionSwitch += OnSessionSwitch;

                Task.Run(async () =>
                {
                    await Task.Delay(1000);
                    if (!TriggerBootEnabled) return;
                    await CaptureUserBehavior(internalEvent: "boot");
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[BehaviorService] Trigger init note: {ex.Message}");
            }
        }

        private async void OnSessionSwitch(object sender, SessionSwitchEventArgs e)
        {
            try
            {
                if (!TriggerUnlockEnabled) return;
                if (e.Reason == SessionSwitchReason.SessionUnlock)
                    await CaptureUserBehavior(internalEvent: "unlock");
                else if (e.Reason == SessionSwitchReason.SessionLock)
                    await CaptureUserBehavior(internalEvent: "lock");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[BehaviorService] SessionSwitch error: {ex.Message}");
            }
        }

        // ── Public Behavioral API ────────────────────────────────

        /// <summary>
        /// Evaluates current user activity and returns a pure Behavioral Data model
        /// (no raw vector lists).
        /// </summary>
        public async Task<UserBehaviorData> CaptureUserBehavior(string internalEvent = "auto")
        {
            var now = DateTime.Now;
            var activeApp = GetTopForegroundApp();
            var runningApps = GetUserApps();
            var networkEnv = GetNetworkEnvironment();
            CurrentAudio = AudioEndpoint.Current();
            bool headphonesOn = CurrentAudio?.LooksLikeHeadphones ?? false;

            // Detect audio event internally
            if (TriggerAudioEnabled && CurrentAudio is { } audio)
            {
                if (_lastAudioId != null && audio.Id != _lastAudioId)
                {
                    internalEvent = audio.LooksLikeHeadphones ? "headphone_connected"
                                  : _lastHeadphoneState ? "headphone_disconnected"
                                  : "audio_changed";
                }
                _lastAudioId = audio.Id;
                _lastHeadphoneState = headphonesOn;
            }

            // Track Markov app transition & dwell duration
            if (!string.Equals(activeApp, _currentApp, StringComparison.OrdinalIgnoreCase))
            {
                _previousApp = string.IsNullOrEmpty(_currentApp) ? "SessionStart" : _currentApp;
                _currentApp = activeApp;
                _appEnteredAt = now;
                _recentSwitchTimestamps.Enqueue(now);
            }

            // Keep only switches within the last 10 minutes to measure multitasking intensity
            while (_recentSwitchTimestamps.Count > 0 && (now - _recentSwitchTimestamps.Peek()).TotalMinutes > 10)
            {
                _recentSwitchTimestamps.Dequeue();
            }

            double dwellSeconds = (now - _appEnteredAt).TotalSeconds;
            bool isIdle = GetUserIdleSeconds() > 120 || internalEvent == "lock";

            // Synthesize raw signals into Behavioral Output
            var behavior = SynthesizeBehavior(
                now: now,
                internalEvent: internalEvent,
                activeApp: activeApp,
                previousApp: _previousApp,
                coOccurringApps: runningApps,
                dwellSeconds: dwellSeconds,
                switchesIn10Min: _recentSwitchTimestamps.Count,
                isIdle: isIdle,
                headphonesOn: headphonesOn,
                networkEnv: networkEnv
            );

            _currentBehavior = behavior;

            if (internalEvent != "auto" || now - _lastStored > TimeSpan.FromSeconds(30))
            {
                _lastStored = now;
                await StoreBehaviorData(behavior);
            }

            return behavior;
        }

        /// <summary>Returns the latest inferred user behavior (null if not yet evaluated).</summary>
        public UserBehaviorData? GetCurrentBehavior() => _currentBehavior;

        /// <summary>Persists the inferred behavioral state (not raw vectors) to SQLite.</summary>
        public async Task StoreBehaviorData(UserBehaviorData behavior)
        {
            try
            {
                using var db = new ZariContext();
                var log = new ContextLog
                {
                    Timestamp   = behavior.ObservedAt,
                    TriggerType = behavior.HabitSignature,
                    ActiveApp   = behavior.BehavioralState,
                    SystemState = $"{behavior.EngagementPattern} | {behavior.WorkflowTransition} | Dwell:{behavior.BehaviorDurationSec:F0}s",
                    WifiSsid    = $"Conf:{behavior.Confidence:F2}",
                    RunningApps = string.Empty // Intentionally omitted: storing behavior, not raw app vectors
                };
                db.ContextLogs.Add(log);
                await db.SaveChangesAsync();
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[BehaviorService] Store error: {ex.Message}");
            }
        }

        // ── Behavioral Synthesis Engine (Signals -> Behavior) ────

        private static UserBehaviorData SynthesizeBehavior(
            DateTime now,
            string internalEvent,
            string activeApp,
            string previousApp,
            List<string> coOccurringApps,
            double dwellSeconds,
            int switchesIn10Min,
            bool isIdle,
            bool headphonesOn,
            string networkEnv)
        {
            string appLower = activeApp.ToLowerInvariant();
            string allAppsLower = string.Join(" ", coOccurringApps).ToLowerInvariant();

            // 1. Determine Behavioral State (Intent)
            string behavioralState;
            double confidence = 0.85;

            if (isIdle)
            {
                behavioralState = "Disengaged_Idle";
                confidence = 0.95;
            }
            else if (internalEvent == "boot" || internalEvent == "unlock")
            {
                behavioralState = "Session_Initiation";
                confidence = 0.90;
            }
            else if (appLower.Contains("code") || appLower.Contains("studio") || appLower.Contains("idea") || appLower.Contains("git"))
            {
                behavioralState = "Software_Development";
                confidence = 0.92;
            }
            else if (appLower.Contains("word") || appLower.Contains("docs") || appLower.Contains("notion") || appLower.Contains("obsidian"))
            {
                behavioralState = "Document_Authoring";
                confidence = 0.88;
            }
            else if (appLower.Contains("zoom") || appLower.Contains("teams") || appLower.Contains("meet") || appLower.Contains("discord"))
            {
                behavioralState = "Collaborative_Communication";
                confidence = 0.90;
            }
            else if (headphonesOn && (appLower.Contains("spotify") || appLower.Contains("vlc") || appLower.Contains("youtube") || allAppsLower.Contains("spotify")))
            {
                behavioralState = "Focused_Audio_Media";
                confidence = 0.91;
            }
            else if (appLower.Contains("chrome") || appLower.Contains("edge") || appLower.Contains("firefox") || appLower.Contains("brave"))
            {
                behavioralState = dwellSeconds > 90 ? "Deep_Web_Research" : "Quick_Information_Lookup";
                confidence = 0.80;
            }
            else
            {
                behavioralState = $"Active_Task_({activeApp})";
                confidence = 0.75;
            }

            // 2. Determine Engagement Pattern
            string engagementPattern;
            if (isIdle)
                engagementPattern = "Passive_Away";
            else if (dwellSeconds >= 300 && switchesIn10Min <= 3)
                engagementPattern = "Deep_Sustained_Focus";
            else if (switchesIn10Min >= 8)
                engagementPattern = "High_Frequency_Context_Switching";
            else
                engagementPattern = "Normal_Steady_Engagement";

            // 3. Construct Workflow Transition
            string workflowTransition = $"{previousApp} -> {activeApp}";

            // 4. Construct Circadian + Environmental Habit Signature
            string timePeriod = now.Hour switch
            {
                >= 5 and < 12  => "Morning",
                >= 12 and < 17 => "Afternoon",
                >= 17 and < 22 => "Evening",
                _              => "LateNight"
            };
            string dayType = (now.DayOfWeek == DayOfWeek.Saturday || now.DayOfWeek == DayOfWeek.Sunday) ? "Weekend" : "Weekday";
            string audioCue = headphonesOn ? "AudioIsolated" : "OpenAudio";
            string habitSignature = $"{dayType}_{timePeriod}_{networkEnv}_{audioCue}";

            return new UserBehaviorData
            {
                ObservedAt          = now,
                BehavioralState     = behavioralState,
                WorkflowTransition  = workflowTransition,
                EngagementPattern   = engagementPattern,
                HabitSignature      = habitSignature,
                BehaviorDurationSec = Math.Round(dwellSeconds, 1),
                Confidence          = confidence
            };
        }

        // ── Native Win32 & System Helpers (Internal Only) ────────

        [DllImport("user32.dll")]
        private static extern IntPtr GetForegroundWindow();

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);

        [StructLayout(LayoutKind.Sequential)]
        private struct LASTINPUTINFO
        {
            public uint cbSize;
            public uint dwTime;
        }

        [DllImport("user32.dll")]
        private static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

        private static double GetUserIdleSeconds()
        {
            var info = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
            if (!GetLastInputInfo(ref info)) return 0;
            uint idleTicks = unchecked((uint)Environment.TickCount - info.dwTime);
            return idleTicks / 1000.0;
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
                .ToList();
        }

        private static string GetTopForegroundApp()
        {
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
            catch { }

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

        private static string GetNetworkEnvironment()
        {
            try
            {
                foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
                {
                    if (ni.OperationalStatus == OperationalStatus.Up &&
                        ni.NetworkInterfaceType != NetworkInterfaceType.Loopback)
                        return "Connected";
                }
            }
            catch { }
            return "Offline";
        }

        public void Dispose()
        {
            if (!_isDisposed)
            {
                try { SystemEvents.SessionSwitch -= OnSessionSwitch; }
                catch { }
                _isDisposed = true;
            }
        }
    }
}
