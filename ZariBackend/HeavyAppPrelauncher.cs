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
//    - its windows stay out of sight until the user brings it up; if they have
//      not within 10 minutes, it is ended while still minimised. No WM_CLOSE: an
//      "exit?" prompt would pop up over the user's work, and an app the user never
//      touched holds no work of theirs. Once the user uses it, it is theirs.
//    - tracked by process, not by window: IDEs swap windows (splash → welcome →
//      project frame), and a lost window handle used to drop the app unclosed.
//  Out of sight from the first window: a WinEvent hook (WindowGuard) hides the
//  splash screen and minimises every other window the app shows the moment it
//  appears, instead of waiting ~7 s for the main frame and minimising it then.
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
        public static readonly TimeSpan UnusedTimeout = TimeSpan.FromMinutes(10);

        private sealed class Launched
        {
            public required string App { get; init; }
            public required int Pid { get; init; }
            public required string Exe { get; init; }
            public DateTime At { get; init; }
            public bool UsedByUser { get; set; }
            public WindowGuard? Guard { get; set; }
        }

        public enum Step { Keep, Gone, Used, End }

        /// <summary>Pure decision (unit-tested): what to do with one pre-launched app on this tick.</summary>
        public static Step Next(bool alive, bool usedByUser, DateTime launchedAt, DateTime now) =>
            !alive ? Step.Gone
            : usedByUser ? Step.Used
            : now - launchedAt > UnusedTimeout ? Step.End
            : Step.Keep;

        private readonly ConcurrentDictionary<string, Launched> _launched = new(StringComparer.Ordinal);
        private readonly ConcurrentDictionary<string, DateTime> _lastAttempt = new(StringComparer.Ordinal);

        /// <summary>How long after ZARI starts an app its appearance is not a user launch.</summary>
        public static readonly TimeSpan RecentStart = TimeSpan.FromMinutes(5);

        /// <summary>
        /// True while ZARI keeps <paramref name="app"/> pre-launched, or started it in the last
        /// <see cref="RecentStart"/>: an IDE that restores its own window is dropped from the
        /// pre-launched list as "used" at once, and must not count as the user's launch.
        /// </summary>
        public bool IsPrelaunched(string app) =>
            _launched.ContainsKey(app) || (_lastAttempt.TryGetValue(app, out var t) && DateTime.Now - t < RecentStart);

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
            // The hook is in place before the process exists, so not even the splash screen gets a frame on screen.
            var guard = new WindowGuard(exe!, userWindow);
            Process? p;
            try
            {
                p = Process.Start(new ProcessStartInfo(exe!)
                {
                    UseShellExecute = true, WorkingDirectory = Path.GetDirectoryName(exe)!,
                    WindowStyle = ProcessWindowStyle.Minimized,   // honoured by apps that read nCmdShow
                });
            }
            catch (Exception ex) { guard.Dispose(); return $"[Prelaunch] {pick.App}: start failed: {ex.Message}"; }
            if (p == null) { guard.Dispose(); return $"[Prelaunch] {pick.App}: start failed"; }

            var sw = Stopwatch.StartNew();
            IntPtr main = IntPtr.Zero;
            while (sw.Elapsed < TimeSpan.FromSeconds(90) && !ct.IsCancellationRequested && !guard.UserTookOver)
            {
                main = guard.MainWindow() ?? MainIdeWindow(exe!);
                if (main != IntPtr.Zero) break;
                await Task.Delay(100, ct).ContinueWith(_ => { });
            }
            if (guard.UserTookOver) { guard.Dispose(); p.Dispose(); return $"[Prelaunch] {pick.App}: the user opened it while it was starting"; }
            if (main == IntPtr.Zero) { guard.Dispose(); p.Dispose(); return $"[Prelaunch] {pick.App}: started, no main window within 90 s"; }

            ShowWindow(main, SW_SHOWMINNOACTIVE);           // no-op when the guard already minimised it
            if (userWindow != IntPtr.Zero) SetForegroundWindow(userWindow);
            _launched[pick.App] = new Launched { App = pick.App, Pid = p.Id, Exe = exe!, At = DateTime.Now, Guard = guard };
            p.Dispose();
            return $"[Prelaunch] {pick.App}: running minimised after {sw.Elapsed.TotalSeconds:F1} s (kept out of sight from the start) – opens in < 1 s";
        }

        /// <summary>Call every tick: marks pre-launched apps the user brought up; ends unused ones after 10 min.</summary>
        public List<string> Maintain(DateTime now)
        {
            var log = new List<string>();
            GetWindowThreadProcessId(GetForegroundWindow(), out uint fgPid);
            foreach (var (app, l) in _launched)
            {
                using Process? p = OurProcess(l);
                // The guard stays on until the user takes over, so the app itself un-minimising is undone
                // and only the user's own action counts.
                if (p != null && (l.Guard != null ? l.Guard.UserTookOver
                                                  : fgPid == (uint)l.Pid || LaunchBenchmark.VisibleWindows(l.Exe).Any(h => !IsIconic(h))))
                    l.UsedByUser = true;

                switch (Next(p != null, l.UsedByUser, l.At, now))
                {
                    case Step.Gone:
                        Forget(app, l);
                        break;
                    case Step.Used:
                        Forget(app, l);
                        log.Add($"[Prelaunch] {app}: opened by the user");
                        break;
                    case Step.End:
                        try { p!.Kill(entireProcessTree: true); } catch { /* exited meanwhile */ }
                        Forget(app, l);
                        log.Add($"[Prelaunch] {app}: not used within {UnusedTimeout.TotalMinutes:F0} min – ended quietly (still minimised)");
                        break;
                }
            }
            return log;
        }

        private void Forget(string app, Launched l) { l.Guard?.Dispose(); _launched.TryRemove(app, out _); }

        /// <summary>The process ZARI started, or null once it has exited (a reused PID with another exe is not ours).</summary>
        private static Process? OurProcess(Launched l)
        {
            try
            {
                var p = Process.GetProcessById(l.Pid);
                if (!p.HasExited && string.Equals(p.ProcessName, Path.GetFileNameWithoutExtension(l.Exe), StringComparison.OrdinalIgnoreCase))
                    return p;
                p.Dispose();
            }
            catch { /* no such process */ }
            return null;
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

        /// <summary>
        /// Keeps a pre-launched app out of sight from its very first window. A WinEvent hook
        /// (own thread + message loop) sees every top-level window the app shows: splash screens
        /// are hidden, other windows minimised without activation, and focus goes back to the
        /// user's window. Only when the app's window takes the foreground after real user input
        /// (taskbar click, Alt-Tab, Start menu, toast) has the user taken over and the guard
        /// steps aside; the app un-minimising itself is undone (see IsUserTakeover).
        /// </summary>
        public sealed class WindowGuard : IDisposable
        {
            // Calibration: a taskbar click is instant, but a Start-menu / toast / ZARI "Open" relaunch of a
            // running IDE goes through a second JVM instance and can take several seconds to hand over.
            private const uint UserInputMs = 10_000;

            /// <summary>
            /// Pure rule (unit-tested): did the user bring the app up? Only a foreground switch counts:
            /// Windows lets a background app take the foreground only when the user's action (taskbar,
            /// Alt-Tab, Start menu, toast, ZARI's Open button) grants it. An app un-minimising itself
            /// (MINIMIZEEND without the foreground) is the IDE, not the user, and is minimised again.
            /// </summary>
            public static bool IsUserTakeover(uint evt, uint msSinceUserInput) =>
                evt == EVENT_SYSTEM_FOREGROUND && msSinceUserInput < UserInputMs;

            private readonly string _exeName;
            private readonly IntPtr _userWindow;
            private readonly ConcurrentDictionary<uint, bool> _isTarget = new();
            private readonly ConcurrentQueue<IntPtr> _seen = new();
            private readonly ManualResetEventSlim _ready = new();
            private WinEventProc? _proc;        // field keeps the delegate alive for the native hook
            private uint _threadId;
            private volatile bool _userTookOver;

            public bool UserTookOver => _userTookOver;

            public WindowGuard(string exe, IntPtr userWindow)
            {
                _exeName = Path.GetFileName(exe);
                _userWindow = userWindow;
                new Thread(Run) { IsBackground = true, Name = "PrelaunchWindowGuard" }.Start();
                _ready.Wait(2000);
            }

            /// <summary>The app's first titled, non-splash, unowned window still alive (its main frame), or null.</summary>
            public IntPtr? MainWindow()
            {
                foreach (var h in _seen)
                    if (IsWindow(h) && GetWindow(h, GW_OWNER) == IntPtr.Zero && Title(h) is { Length: > 0 } t && !IsSplash(t))
                        return h;
                return null;
            }

            private void Run()
            {
                _threadId = GetCurrentThreadId();
                _proc = OnEvent;
                const uint flags = WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS;
                var hooks = new[]
                {
                    SetWinEventHook(EVENT_OBJECT_SHOW, EVENT_OBJECT_SHOW, IntPtr.Zero, _proc, 0, 0, flags),
                    SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, IntPtr.Zero, _proc, 0, 0, flags),
                    SetWinEventHook(EVENT_SYSTEM_MINIMIZEEND, EVENT_SYSTEM_MINIMIZEEND, IntPtr.Zero, _proc, 0, 0, flags),
                };
                _ready.Set();
                while (GetMessage(out var msg, IntPtr.Zero, 0, 0) > 0) { TranslateMessage(ref msg); DispatchMessage(ref msg); }
                foreach (var h in hooks) if (h != IntPtr.Zero) UnhookWinEvent(h);
            }

            private void OnEvent(IntPtr hook, uint evt, IntPtr hwnd, int idObject, int idChild, uint thread, uint time)
            {
                try
                {
                    if (_userTookOver || hwnd == IntPtr.Zero || idObject != OBJID_WINDOW || idChild != 0) return;
                    if (GetAncestor(hwnd, GA_ROOT) != hwnd) return;
                    GetWindowThreadProcessId(hwnd, out uint pid);
                    if (!_isTarget.GetOrAdd(pid, id => string.Equals(Path.GetFileName(AppLocator.ImagePath((int)id)), _exeName,
                                                                     StringComparison.OrdinalIgnoreCase))) return;

                    if (IsUserTakeover(evt, MsSinceUserInput()))
                    {
                        _userTookOver = true;
                        // A restore just before (MINIMIZEEND) was minimised again; give the user the window.
                        if (IsIconic(hwnd)) ShowWindowAsync(hwnd, SW_RESTORE);
                        return;
                    }
                    if (!_seen.Contains(hwnd)) _seen.Enqueue(hwnd);
                    ShowWindowAsync(hwnd, IsSplash(Title(hwnd)) ? SW_HIDE : SW_SHOWMINNOACTIVE);
                    if (evt == EVENT_SYSTEM_FOREGROUND && _userWindow != IntPtr.Zero) SetForegroundWindow(_userWindow);
                }
                catch { /* a window that vanished mid-event: nothing to hide */ }
            }

            private static bool IsSplash(string title) => title.Contains("splash", StringComparison.OrdinalIgnoreCase);

            private static uint MsSinceUserInput()
            {
                var info = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
                return GetLastInputInfo(ref info) ? unchecked((uint)Environment.TickCount - info.dwTime) : uint.MaxValue;
            }

            public void Dispose()
            {
                if (_threadId != 0) PostThreadMessage(_threadId, WM_QUIT, IntPtr.Zero, IntPtr.Zero);
            }

            private delegate void WinEventProc(IntPtr hook, uint evt, IntPtr hwnd, int idObject, int idChild, uint thread, uint time);
            [StructLayout(LayoutKind.Sequential)] private struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
            [StructLayout(LayoutKind.Sequential)] private struct MSG { public IntPtr hwnd; public uint message; public IntPtr wParam, lParam; public uint time; public int x, y; }

            public const uint EVENT_SYSTEM_FOREGROUND = 0x0003, EVENT_SYSTEM_MINIMIZEEND = 0x0017, EVENT_OBJECT_SHOW = 0x8002;
            private const uint WINEVENT_OUTOFCONTEXT = 0x0000, WINEVENT_SKIPOWNPROCESS = 0x0002, WM_QUIT = 0x0012, GA_ROOT = 2, GW_OWNER = 4;
            private const int OBJID_WINDOW = 0, SW_HIDE = 0, SW_RESTORE = 9;

            [DllImport("user32.dll")] private static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr hmod, WinEventProc proc, uint pid, uint tid, uint flags);
            [DllImport("user32.dll")] private static extern bool UnhookWinEvent(IntPtr hook);
            [DllImport("user32.dll")] private static extern int GetMessage(out MSG msg, IntPtr h, uint min, uint max);
            [DllImport("user32.dll")] private static extern bool TranslateMessage(ref MSG msg);
            [DllImport("user32.dll")] private static extern IntPtr DispatchMessage(ref MSG msg);
            [DllImport("user32.dll")] private static extern bool PostThreadMessage(uint tid, uint msg, IntPtr w, IntPtr l);
            [DllImport("user32.dll")] private static extern IntPtr GetAncestor(IntPtr h, uint flags);
            [DllImport("user32.dll")] private static extern IntPtr GetWindow(IntPtr h, uint cmd);
            [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
            [DllImport("user32.dll")] private static extern bool ShowWindowAsync(IntPtr h, int cmd);
            [DllImport("user32.dll")] private static extern bool GetLastInputInfo(ref LASTINPUTINFO info);
            [DllImport("kernel32.dll")] private static extern uint GetCurrentThreadId();
        }

        private static string Title(IntPtr h)
        {
            var sb = new System.Text.StringBuilder(GetWindowTextLength(h) + 1);
            GetWindowText(h, sb, sb.Capacity);
            return sb.ToString();
        }

        private const int SW_SHOWMINNOACTIVE = 7;
        [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
        [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr h);
        [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr h, int cmd);
        [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr h);
        [DllImport("user32.dll")] private static extern bool IsWindow(IntPtr h);
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        [DllImport("user32.dll")] private static extern int GetWindowTextLength(IntPtr h);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int max);
    }
}
