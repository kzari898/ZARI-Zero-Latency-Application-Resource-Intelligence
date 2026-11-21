// ============================================================
//  AppWarmer.cs
//  The preload itself: reads an app's executable, DLLs and resource
//  packs so Windows keeps them in its file cache (standby memory).
//  The next launch then reads from RAM instead of disk, which is
//  where most of a cold start goes.
//
//  Why not a CREATE_SUSPENDED process (the old approach):
//    - a suspended process has only the .exe and ntdll mapped; its
//      DLLs load after it is resumed, so it saves almost nothing;
//    - the user starts apps from the Start menu / taskbar, which
//      creates a NEW process, so the suspended copy was never used
//      and sat in memory until it was killed 15 minutes later;
//    - for single-instance apps a resumed hidden copy can grab the
//      instance lock and swallow the user's real launch.
//  Warming the cache helps every launch path and leaves nothing running.
//
//  Safety: runs on a background thread in Windows background I/O mode,
//  stops at a per-app byte budget, and skips when free RAM is low.
// ============================================================

using System.Collections.Concurrent;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace ZariBackend
{
    public sealed record WarmResult(string App, string? Exe, int Files, long Bytes, TimeSpan Elapsed, string? Skipped)
    {
        public bool Warmed => Skipped == null;
        public override string ToString() => Warmed
            ? $"{App}: warmed {Files} files, {Bytes / 1048576.0:F0} MB in {Elapsed.TotalMilliseconds:F0} ms"
            : $"{App}: skipped ({Skipped})";
    }

    public sealed class AppWarmer
    {
        public static readonly TimeSpan RewarmAfter = TimeSpan.FromMinutes(10);
        public const long DefaultBudgetBytes = 512L * 1024 * 1024;
        public const long MinFreeRamBytes    = 1536L * 1024 * 1024;
        public const long MaxIdeBudgetBytes  = 3L * 1024 * 1024 * 1024;
        private const int MaxFiles = 6000;

        private static readonly HashSet<string> WarmExtensions = new(StringComparer.OrdinalIgnoreCase)
        {
            ".exe", ".dll", ".pak", ".asar", ".dat", ".bin", ".node", ".jar", ".jsa", ".modules",
            ".js", ".json", ".ico", ".mui", ".winmd", ".cfg", ".so", ".lib"
        };

        private readonly long _budget;
        private readonly ConcurrentDictionary<string, DateTime> _lastWarm = new(StringComparer.Ordinal);

        public AppWarmer(long budgetBytes = DefaultBudgetBytes) => _budget = budgetBytes;

        public bool RecentlyWarmed(string app) =>
            _lastWarm.TryGetValue(app, out var t) && DateTime.UtcNow - t < RewarmAfter;

        public Task<WarmResult> WarmAsync(string app, string? exePath, CancellationToken ct = default) =>
            Task.Factory.StartNew(() => Warm(app, exePath, ct), ct,
                TaskCreationOptions.LongRunning, TaskScheduler.Default);

        public WarmResult Warm(string app, string? exePath, CancellationToken ct = default)
        {
            if (exePath == null || !File.Exists(exePath))
                return new WarmResult(app, exePath, 0, 0, TimeSpan.Zero, "executable not found on this PC");
            if (RecentlyWarmed(app))
                return new WarmResult(app, exePath, 0, 0, TimeSpan.Zero, "already warm");
            long? freeRam = FreeRamBytes();
            if (freeRam is long free && free < MinFreeRamBytes + _budget / 2)
                return new WarmResult(app, exePath, 0, 0, TimeSpan.Zero, $"low free RAM ({free / 1048576} MB)");

            // Java IDEs (Android Studio, IntelliJ, PyCharm...) load ~1-3 GB of jars at
            // startup; a 512 MB budget stops half-way. They get the files they really
            // load, in load order, and a budget sized to free RAM (keeping 3 GB free).
            // Games get the same large budget over all their data files (textures, sound banks,
            // packs): starting a game hidden is not possible (fullscreen mode switch, audio), so
            // loading its files into RAM is how a game is "loaded in the background".
            string? ideRoot = JvmIdeRoot(exePath);
            bool game = ideRoot == null && LooksLikeGame(exePath);
            bool heavy = ideRoot != null || game;
            long budget = !heavy ? _budget
                : Math.Clamp((freeRam ?? 0) - 3L * 1024 * 1024 * 1024, _budget, MaxIdeBudgetBytes);
            int maxFiles = !heavy ? MaxFiles : 20000;
            var order = ideRoot != null ? JvmIdeFiles(exePath, ideRoot) : FilesToWarm(exePath, allFiles: game);

            var sw = Stopwatch.StartNew();
            int files = 0; long bytes = 0;
            bool background = SetThreadPriority(GetCurrentThread(), THREAD_MODE_BACKGROUND_BEGIN);
            var buffer = new byte[1 << 20];
            try
            {
                foreach (var f in order)
                {
                    if (ct.IsCancellationRequested || bytes >= budget || files >= maxFiles) break;
                    try
                    {
                        using var fs = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete,
                                                      1, FileOptions.SequentialScan);
                        int read;
                        while ((read = fs.Read(buffer, 0, buffer.Length)) > 0)
                        {
                            bytes += read;
                            if (bytes >= budget) break;
                        }
                        files++;
                    }
                    catch { /* locked or access denied: skip the file */ }
                }
            }
            finally
            {
                if (background) SetThreadPriority(GetCurrentThread(), THREAD_MODE_BACKGROUND_END);
            }
            _lastWarm[app] = DateTime.UtcNow;
            return new WarmResult(app, exePath, files, bytes, sw.Elapsed, null);
        }

        /// <summary>
        /// The exe first, then the files next to it, then sub-folders (breadth first).
        /// For apps that keep the exe in a "bin" folder (Android Studio, JetBrains,
        /// Java apps) the install root above "bin" is warmed.
        /// </summary>
        internal static IEnumerable<string> FilesToWarm(string exePath, bool allFiles = false)
        {
            yield return exePath;
            string dir = Path.GetDirectoryName(exePath)!;
            string root = string.Equals(Path.GetFileName(dir), "bin", StringComparison.OrdinalIgnoreCase)
                ? Path.GetDirectoryName(dir) ?? dir : dir;
            // Unreal games: <Game>\Binaries\Win64\X.exe, data in <Game>\Content\Paks.
            if (string.Equals(Path.GetFileName(Path.GetDirectoryName(dir)), "Binaries", StringComparison.OrdinalIgnoreCase))
                root = Path.GetDirectoryName(Path.GetDirectoryName(dir)!) ?? root;

            // Never sweep a whole system folder (explorer.exe, notepad.exe, Taskmgr.exe live there).
            string win = Environment.GetFolderPath(Environment.SpecialFolder.Windows);
            if (root.StartsWith(win, StringComparison.OrdinalIgnoreCase)) yield break;

            var queue = new Queue<(string Dir, int Depth)>();
            queue.Enqueue((root, 0));
            while (queue.Count > 0)
            {
                var (d, depth) = queue.Dequeue();
                string[] entries;
                try { entries = Directory.GetFiles(d); } catch { continue; }
                foreach (var f in entries.OrderBy(f => !f.EndsWith(".dll", StringComparison.OrdinalIgnoreCase)))
                    if (!string.Equals(f, exePath, StringComparison.OrdinalIgnoreCase) && (allFiles || WarmExtensions.Contains(Path.GetExtension(f))))
                        yield return f;
                if (depth >= 4) continue;
                try
                {
                    foreach (var sub in Directory.GetDirectories(d))
                    {
                        string name = Path.GetFileName(sub);
                        if (name.Equals("locales", StringComparison.OrdinalIgnoreCase) ||
                            name.Equals("logs", StringComparison.OrdinalIgnoreCase) ||
                            name.StartsWith("uninst", StringComparison.OrdinalIgnoreCase)) continue;
                        queue.Enqueue((sub, depth + 1));
                    }
                }
                catch { }
            }
        }

        /// <summary>A game install (Steam/Epic/Xbox/GOG library or a "Games" folder), judged by its path.</summary>
        internal static bool LooksLikeGame(string exePath) =>
            new[] { @"\steamapps\common\", @"\Epic Games\", @"\XboxGames\", @"\GOG Games\", @"\Games\" }
                .Any(m => exePath.Contains(m, StringComparison.OrdinalIgnoreCase)) &&
            !exePath.Contains(@"\Epic Games\Launcher\", StringComparison.OrdinalIgnoreCase);

        /// <summary>Install root of a JetBrains/Java IDE (has jbr\ and lib\*.jar next to bin\), else null.</summary>
        internal static string? JvmIdeRoot(string exePath)
        {
            string dir = Path.GetDirectoryName(exePath)!;
            if (!string.Equals(Path.GetFileName(dir), "bin", StringComparison.OrdinalIgnoreCase)) return null;
            string root = Path.GetDirectoryName(dir)!;
            bool jvm = Directory.Exists(Path.Combine(root, "jbr")) || File.Exists(Path.Combine(root, "product-info.json"));
            bool jars = Directory.Exists(Path.Combine(root, "lib")) &&
                        Directory.EnumerateFiles(Path.Combine(root, "lib"), "*.jar").Any();
            return jvm && jars ? root : null;
        }

        // Plugins Android Studio / IntelliJ load first on every start.
        private static readonly string[] CorePlugins =
        {
            "android", "Kotlin", "java", "gradle", "gradle-java", "android-gradle-dsl", "properties",
            "Groovy", "git4idea", "platform-images", "toml", "yaml", "json", "terminal", "sdk-updates",
        };

        /// <summary>
        /// Load order of a JVM IDE: launcher + JVM (bin, jbr), core jars (largest first:
        /// app.jar / lib.jar hold the platform), core plugins, then every other plugin
        /// (all plugin jars are scanned for descriptors at startup).
        /// </summary>
        internal static IEnumerable<string> JvmIdeFiles(string exePath, string root)
        {
            static IEnumerable<string> All(string dir, string pattern = "*") =>
                Directory.Exists(dir) ? SafeFiles(dir, pattern) : Array.Empty<string>();
            static IEnumerable<string> BySizeDesc(IEnumerable<string> files) =>
                files.Select(f => (f, n: SafeLength(f))).OrderByDescending(t => t.n).Select(t => t.f);

            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            IEnumerable<string> Order()
            {
                yield return exePath;
                foreach (var f in All(Path.Combine(root, "bin"))) yield return f;
                foreach (var f in All(Path.Combine(root, "jbr"))) yield return f;
                foreach (var f in BySizeDesc(All(Path.Combine(root, "lib"), "*.jar"))) yield return f;
                foreach (var f in All(Path.Combine(root, "lib"))) yield return f;
                string plugins = Path.Combine(root, "plugins");
                foreach (var p in CorePlugins)
                    foreach (var f in BySizeDesc(All(Path.Combine(plugins, p), "*.jar"))) yield return f;
                foreach (var f in BySizeDesc(All(plugins, "*.jar"))) yield return f;
            }
            foreach (var f in Order())
                if (seen.Add(f) && (WarmExtensions.Contains(Path.GetExtension(f)) || Path.GetFileName(f) == "modules"))
                    yield return f;
        }

        private static IEnumerable<string> SafeFiles(string dir, string pattern)
        {
            try { return Directory.GetFiles(dir, pattern, SearchOption.AllDirectories); }
            catch { return Array.Empty<string>(); }
        }

        private static long SafeLength(string f)
        {
            try { return new FileInfo(f).Length; } catch { return 0; }
        }

        // ── Win32 ────────────────────────────────────────────────

        private const int THREAD_MODE_BACKGROUND_BEGIN = 0x00010000;
        private const int THREAD_MODE_BACKGROUND_END   = 0x00020000;

        [DllImport("kernel32.dll")] private static extern IntPtr GetCurrentThread();
        [DllImport("kernel32.dll")] private static extern bool SetThreadPriority(IntPtr hThread, int nPriority);

        [StructLayout(LayoutKind.Sequential)]
        private struct MEMORYSTATUSEX
        {
            public uint dwLength, dwMemoryLoad;
            public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile,
                         ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX m);

        internal static long? FreeRamBytes()
        {
            var m = new MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<MEMORYSTATUSEX>() };
            return GlobalMemoryStatusEx(ref m) ? (long)m.ullAvailPhys : null;
        }
    }
}
