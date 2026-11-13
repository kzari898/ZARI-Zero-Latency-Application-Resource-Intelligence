// ============================================================
//  LaunchBenchmark.cs  –  ZariBackend --bench-launch [app ...]
//  Measures how long a preloaded (cache-warmed) app takes from the
//  launch request to its first visible window, on this PC.
//
//  Only apps that have no open window are tested, and only the windows /
//  processes the benchmark itself started are closed afterwards (WM_CLOSE
//  first, kill after 5 s). Results: Documents\ZARI_Data\launch_bench.json.
//
//  A true cold start (empty file cache) needs admin rights to flush the
//  cache, so it is not measured; the "warm" number is what a correct
//  ZARI preload gives the user.
// ============================================================

using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;

namespace ZariBackend
{
    public sealed record LaunchResult(string App, string? Exe, double? WarmMs, double? FirstWindowMs, string? Note,
                                      double? ReadyMs = null, IReadOnlyList<string>? Windows = null)
    {
        public bool UnderOneSecond => FirstWindowMs is < 1000;
        public override string ToString() => FirstWindowMs is double ms
            ? $"{App,-18} first window {ms,7:F0} ms {(UnderOneSecond ? "(< 1 s)" : "(>= 1 s)")}" +
              (ReadyMs is double r && r > ms + 1 ? $", main window {r:F0} ms" : "") +
              $"   (warm-up {WarmMs:F0} ms)" + (Windows is { Count: > 0 } w ? $"{Environment.NewLine}      windows: {string.Join(" | ", w)}" : "")
            : $"{App,-18} not measured: {Note}";
    }

    public static class LaunchBenchmark
    {
        public static async Task<List<LaunchResult>> RunAsync(IEnumerable<string> apps, AppLocator locator, TimeSpan? timeout = null)
        {
            var warmer = new AppWarmer();
            var results = new List<LaunchResult>();
            foreach (var label in apps.Select(AppName.Normalize).Distinct())
            {
                string? exe = locator.Resolve(label);
                if (exe == null) { results.Add(new(label, null, null, null, "executable not found")); continue; }
                if (VisibleWindows(exe).Count > 0) { results.Add(new(label, exe, null, null, "already open – skipped so nothing of yours is closed")); continue; }

                var warm = warmer.Warm(label, exe);
                var r = await MeasureAsync(label, exe, warm.Elapsed.TotalMilliseconds, timeout ?? TimeSpan.FromSeconds(30));
                results.Add(r);
                Console.WriteLine($"[bench] {r}");
                await Task.Delay(1500);   // let the closed app finish shutting down
            }
            Save(results);
            return results;
        }

        private static async Task<LaunchResult> MeasureAsync(string label, string exe, double warmMs, TimeSpan timeout)
        {
            var before = new HashSet<IntPtr>(VisibleWindows(exe));
            DateTime started = DateTime.Now;
            var sw = Stopwatch.StartNew();
            try { StartApp(exe); }
            catch (Exception ex) { return new(label, exe, warmMs, null, $"launch failed: {ex.Message}"); }

            double? firstWindow = null, ready = null;
            var seen = new List<string>();
            var titles = new Dictionary<IntPtr, string>();
            // Watch every new window: the first one (often a splash screen) and the
            // last new one within 15 s of it (the real app window for IDEs).
            while (sw.Elapsed < timeout)
            {
                foreach (var h in VisibleWindows(exe).Where(h => !before.Contains(h) && !titles.ContainsKey(h)))
                {
                    double t = sw.Elapsed.TotalMilliseconds;
                    titles[h] = WindowTitle(h);
                    seen.Add($"{t:F0} ms \"{titles[h]}\"");
                    firstWindow ??= t;
                    ready = t;
                }
                if (firstWindow is double f && sw.Elapsed.TotalMilliseconds - f > 15000) break;
                if (firstWindow != null && LooksLikeSplash(titles.Values) == false && sw.Elapsed.TotalMilliseconds - firstWindow > 3000) break;
                await Task.Delay(10);
            }

            // Close what we opened: windows first, then processes started after the launch.
            await Task.Delay(1500);
            foreach (var h in VisibleWindows(exe).Where(h => !before.Contains(h))) PostMessage(h, WM_CLOSE, IntPtr.Zero, IntPtr.Zero);
            await Task.Delay(5000);
            foreach (var p in ProcessesOf(exe))
            {
                try { if (p.StartTime >= started.AddSeconds(-1)) p.Kill(entireProcessTree: true); } catch { }
                finally { p.Dispose(); }
            }

            return new(label, exe, warmMs, firstWindow, firstWindow == null ? $"no window within {timeout.TotalSeconds:F0} s" : null,
                       ready, seen);
        }

        /// <summary>Starts an app the way the Start menu does. Store apps (WindowsApps) cannot be started by path; their app ID is used.</summary>
        public static void StartApp(string exe)
        {
            var psi = StoreAppId(exe) is { } aumid
                ? new ProcessStartInfo("explorer.exe", $"shell:AppsFolder\\{aumid}") { UseShellExecute = true }
                : new ProcessStartInfo(exe) { UseShellExecute = true, WorkingDirectory = Path.GetDirectoryName(exe)! };
            Process.Start(psi)?.Dispose();
        }

        private static void Save(List<LaunchResult> results)
        {
            try
            {
                string path = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "launch_bench.json");
                Directory.CreateDirectory(Path.GetDirectoryName(path)!);
                File.WriteAllText(path, JsonSerializer.Serialize(new { measured_at = DateTime.Now, results },
                    new JsonSerializerOptions { WriteIndented = true }));
                Console.WriteLine($"[bench] Saved {path}");
            }
            catch (Exception ex) { Console.WriteLine($"[bench] Save failed: {ex.Message}"); }
        }

        /// <summary>
        /// "PackageFamilyName!AppId" for an exe inside a Store package, read from its
        /// AppxManifest.xml; null for normal desktop apps.
        /// </summary>
        internal static string? StoreAppId(string exe)
        {
            const string marker = @"\WindowsApps\";
            int at = exe.IndexOf(marker, StringComparison.OrdinalIgnoreCase);
            if (at < 0) return null;
            string rest = exe[(at + marker.Length)..];
            string folder = rest.Split('\\')[0];                       // Name_Version_Arch__PublisherId
            string pkgDir = exe[..(at + marker.Length)] + folder;
            var parts = folder.Split('_');
            if (parts.Length < 5) return null;
            string family = $"{parts[0]}_{parts[^1]}";
            try
            {
                var doc = System.Xml.Linq.XDocument.Load(Path.Combine(pkgDir, "AppxManifest.xml"));
                string relExe = rest[(folder.Length + 1)..];
                var app = doc.Descendants().Where(e => e.Name.LocalName == "Application")
                    .FirstOrDefault(e => string.Equals((string?)e.Attribute("Executable"), relExe, StringComparison.OrdinalIgnoreCase))
                    ?? doc.Descendants().FirstOrDefault(e => e.Name.LocalName == "Application");
                return app?.Attribute("Id") is { } id ? $"{family}!{id.Value}" : null;
            }
            catch { return null; }
        }

        // ── Window / process helpers ─────────────────────────────

        private static List<Process> ProcessesOf(string exe)
        {
            string name = Path.GetFileNameWithoutExtension(exe);
            var list = new List<Process>();
            foreach (var p in Process.GetProcessesByName(name))
            {
                try { if (string.Equals(p.MainModule?.FileName, exe, StringComparison.OrdinalIgnoreCase)) { list.Add(p); continue; } }
                catch { }
                p.Dispose();
            }
            return list;
        }

        /// <summary>Visible, titled top-level windows whose process runs <paramref name="exe"/>.</summary>
        internal static List<IntPtr> VisibleWindows(string exe)
        {
            var pids = new HashSet<uint>();
            foreach (var p in ProcessesOf(exe)) { pids.Add((uint)p.Id); p.Dispose(); }
            var found = new List<IntPtr>();
            if (pids.Count == 0) return found;
            EnumWindows((h, _) =>
            {
                if (!IsWindowVisible(h) || GetWindow(h, GW_OWNER) != IntPtr.Zero) return true;
                GetWindowThreadProcessId(h, out uint pid);
                if (!pids.Contains(pid)) return true;
                if (GetWindowTextLength(h) == 0) return true;
                if (GetWindowRect(h, out var r) && r.Right - r.Left > 50 && r.Bottom - r.Top > 50) found.Add(h);
                return true;
            }, IntPtr.Zero);
            return found;
        }

        /// <summary>True while every window seen is a splash/loading screen (keep watching for the real one).</summary>
        private static bool LooksLikeSplash(IEnumerable<string> titles) =>
            titles.All(t => t.Length == 0 || t.Contains("splash", StringComparison.OrdinalIgnoreCase) ||
                            t.Contains("loading", StringComparison.OrdinalIgnoreCase) ||
                            t.Equals("Android Studio", StringComparison.OrdinalIgnoreCase));

        private static string WindowTitle(IntPtr h)
        {
            var sb = new StringBuilder(GetWindowTextLength(h) + 1);
            GetWindowText(h, sb, sb.Capacity);
            return sb.ToString();
        }

        [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr h, StringBuilder s, int max);

        private const uint WM_CLOSE = 0x0010, GW_OWNER = 4;
        private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
        [StructLayout(LayoutKind.Sequential)] private struct RECT { public int Left, Top, Right, Bottom; }

        [DllImport("user32.dll")] private static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
        [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr h);
        [DllImport("user32.dll")] private static extern IntPtr GetWindow(IntPtr h, uint cmd);
        [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        [DllImport("user32.dll")] private static extern int GetWindowTextLength(IntPtr h);
        [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr h, out RECT r);
        [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    }
}
