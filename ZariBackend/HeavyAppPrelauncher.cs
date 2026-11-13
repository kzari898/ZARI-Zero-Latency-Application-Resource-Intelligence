// ============================================================
//  HeavyAppPrelauncher.cs  –  opt-in "pre-launch" for Java IDEs
//
//  Cache warming makes Android Studio's files come from RAM, but on this
//  PC its main window still needs ~7 s after that: that is JVM start-up
//  and IDE initialisation (CPU work), which no file preload can remove.
//  Measured: once it is running, launching it again from the Start menu
//  brings it up in < 1 s (979 ms), and restoring its window takes 45 ms.
//
//  So for JVM IDEs (AppWarmer.JvmIdeRoot) the engine can start the app in
//  the background when it is very likely to be opened next, then minimise
//  it without taking focus. Rules:
//    - only with Settings → "Pre-launch heavy apps" switched on (default on);
//    - only for a model or pinned pick at >= 85% (spec LI-2) and >= the
//      user's notification confidence;
//    - only with >= 6 GB free RAM and the safety guard clear;
//    - at most one pre-launch per app per 30 minutes;
//    - if the user has not brought it to the front within 30 minutes it is
//      closed gracefully (WM_CLOSE); once the user uses it, it is theirs.
//  Note: the IDE's splash screen is visible for about a second while it starts.
// ============================================================

using System.Collections.Concurrent;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace ZariBackend
{
    public sealed class HeavyAppPrelauncher
    {
        public const double MinProbability = 0.85;
        public const long MinFreeRamBytes = 6L * 1024 * 1024 * 1024;
        public static readonly TimeSpan Cooldown = TimeSpan.FromMinutes(30);
        public static readonly TimeSpan UnusedTimeout = TimeSpan.FromMinutes(30);

        private sealed class Launched
        {
            public required string App { get; init; }
            public required int Pid { get; init; }
            public IntPtr Window { get; set; }
            public DateTime At { get; init; }
            public bool UsedByUser { get; set; }
        }

        private readonly ConcurrentDictionary<string, Launched> _launched = new(StringComparer.Ordinal);
        private readonly ConcurrentDictionary<string, DateTime> _lastAttempt = new(StringComparer.Ordinal);

        /// <summary>Pure decision (unit-tested): should this pick be pre-launched now?</summary>
        public static string? WhyNot(bool enabled, PreloadPick pick, string? exe, bool isJvmIde, long? freeRam,
                                     double notifyConfidence, bool alreadyRunning, DateTime? lastAttempt, DateTime now)
        {
            if (!enabled) return "pre-launch is off in Settings";
            // Pinned apps qualify too (same probability rule), the verifier's second opinion does not.
            if (pick.Source == PickSource.Verifier) return "not the model's own pick";
            if (exe == null || !isJvmIde) return "not a heavy (JVM) app";
            double need = Math.Max(MinProbability, notifyConfidence);
            if (pick.Probability < need) return $"{pick.Probability:P0} < {need:P0}";
            if (freeRam is long f && f < MinFreeRamBytes) return $"only {f / 1073741824.0:F1} GB RAM free";
            if (alreadyRunning) return "already running";
            if (lastAttempt is DateTime t && now - t < Cooldown) return "pre-launched recently";
            return null;
        }

        /// <summary>Pre-launches the pick if the rules allow it. Returns a log line, or null if nothing happened.</summary>
        public async Task<string?> MaybePrelaunchAsync(bool enabled, PreloadPick pick, string? exe, double notifyConfidence,
                                                      CancellationToken ct)
        {
            bool jvm = exe != null && AppWarmer.JvmIdeRoot(exe) != null;
            bool running = exe != null && Process.GetProcessesByName(Path.GetFileNameWithoutExtension(exe)).Length > 0;
            _lastAttempt.TryGetValue(pick.App, out var last);
            string? why = WhyNot(enabled, pick, exe, jvm, AppWarmer.FreeRamBytes(), notifyConfidence, running,
                                 last == default ? null : last, DateTime.Now);
            if (why != null) return jvm ? $"[Prelaunch] {pick.App}: not pre-launched ({why})" : null;

            _lastAttempt[pick.App] = DateTime.Now;
            IntPtr userWindow = GetForegroundWindow();
            Process? p;
            try { p = Process.Start(new ProcessStartInfo(exe!) { UseShellExecute = true, WorkingDirectory = Path.GetDirectoryName(exe)! }); }
            catch (Exception ex) { return $"[Prelaunch] {pick.App}: start failed: {ex.Message}"; }
            if (p == null) return $"[Prelaunch] {pick.App}: start failed";

            var sw = Stopwatch.StartNew();
            IntPtr main = IntPtr.Zero;
            while (sw.Elapsed < TimeSpan.FromSeconds(90) && !ct.IsCancellationRequested)
            {
                main = MainIdeWindow(exe!);
                if (main != IntPtr.Zero) break;
                await Task.Delay(100, ct).ContinueWith(_ => { });
            }
            if (main == IntPtr.Zero) return $"[Prelaunch] {pick.App}: started, no main window within 90 s";

            ShowWindow(main, SW_SHOWMINNOACTIVE);           // out of the user's way
            if (userWindow != IntPtr.Zero) SetForegroundWindow(userWindow);
            _launched[pick.App] = new Launched { App = pick.App, Pid = p.Id, Window = main, At = DateTime.Now };
            p.Dispose();
            return $"[Prelaunch] {pick.App}: running minimised after {sw.Elapsed.TotalSeconds:F1} s – opens in < 1 s";
        }

        /// <summary>Call every tick: marks pre-launched apps the user brought up; closes unused ones after 30 min.</summary>
        public List<string> Maintain(DateTime now)
        {
            var log = new List<string>();
            IntPtr fg = GetForegroundWindow();
            foreach (var (app, l) in _launched)
            {
                bool alive = IsWindow(l.Window);
                if (!alive) { _launched.TryRemove(app, out _); continue; }
                if (fg == l.Window || !IsIconic(l.Window)) l.UsedByUser = true;
                if (l.UsedByUser) { _launched.TryRemove(app, out _); log.Add($"[Prelaunch] {app}: opened by the user"); continue; }
                if (now - l.At > UnusedTimeout)
                {
                    PostMessage(l.Window, WM_CLOSE, IntPtr.Zero, IntPtr.Zero);
                    _launched.TryRemove(app, out _);
                    log.Add($"[Prelaunch] {app}: not used within {UnusedTimeout.TotalMinutes:F0} min – closed");
                }
            }
            return log;
        }

        /// <summary>The IDE's main frame (titled, not the splash screen), or zero.</summary>
        private static IntPtr MainIdeWindow(string exe)
        {
            foreach (var h in LaunchBenchmark.VisibleWindows(exe))
            {
                int n = GetWindowTextLength(h);
                var sb = new System.Text.StringBuilder(n + 1);
                GetWindowText(h, sb, sb.Capacity);
                string t = sb.ToString();
                if (t.Length > 0 && !t.Equals("splash", StringComparison.OrdinalIgnoreCase)) return h;
            }
            return IntPtr.Zero;
        }

        private const int SW_SHOWMINNOACTIVE = 7;
        private const uint WM_CLOSE = 0x0010;
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr h);
        [DllImport("user32.dll")] private static extern bool IsWindow(IntPtr h);
        [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] private static extern int GetWindowTextLength(IntPtr h);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int max);
    }
}
