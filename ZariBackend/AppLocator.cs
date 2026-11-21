// ============================================================
//  AppLocator.cs
//  Turns a model label ("vs code", "android studio", "edge") into the
//  executable on THIS machine (C:\...\Code.exe).
//
//  The model predicts canonical names, not file names; launching
//  "vs code.exe" fails. Paths come from, in order:
//    1. Learned paths – every tick, open apps are recorded with their
//       real executable (Documents\ZARI_Data\app_paths.json). Any app
//       the user has opened once while ZARI ran resolves exactly.
//    2. Known executable names, resolved through the Windows
//       "App Paths" registry, PATH, and common install folders.
// ============================================================

using System.Collections.Concurrent;
using System.Diagnostics;
using System.Text.Json;
using Microsoft.Win32;

namespace ZariBackend
{
    public sealed class AppLocator
    {
        /// <summary>Canonical label -> executable file names to look for.</summary>
        internal static readonly Dictionary<string, string[]> KnownExecutables = new(StringComparer.Ordinal)
        {
            ["edge"]            = new[] { "msedge.exe" },
            ["chrome"]          = new[] { "chrome.exe" },
            ["firefox"]         = new[] { "firefox.exe" },
            ["brave"]           = new[] { "brave.exe" },
            ["opera"]           = new[] { "opera.exe" },
            ["vs code"]         = new[] { "Code.exe" },
            ["cursor"]          = new[] { "Cursor.exe" },
            ["android studio"]  = new[] { "studio64.exe" },
            ["visual studio"]   = new[] { "devenv.exe" },
            ["intellij idea"]   = new[] { "idea64.exe" },
            ["pycharm"]         = new[] { "pycharm64.exe" },
            ["spotify"]         = new[] { "Spotify.exe" },
            ["discord"]         = new[] { "Discord.exe" },
            ["slack"]           = new[] { "slack.exe" },
            ["telegram"]        = new[] { "Telegram.exe" },
            ["zoom"]            = new[] { "Zoom.exe" },
            ["microsoft teams"] = new[] { "ms-teams.exe", "Teams.exe" },
            ["teams"]           = new[] { "ms-teams.exe", "Teams.exe" },
            ["word"]            = new[] { "WINWORD.EXE" },
            ["excel"]           = new[] { "EXCEL.EXE" },
            ["powerpoint"]      = new[] { "POWERPNT.EXE" },
            ["outlook"]         = new[] { "OUTLOOK.EXE" },
            ["task manager"]    = new[] { "Taskmgr.exe" },
            ["file explorer"]   = new[] { "explorer.exe" },
            ["notepad"]         = new[] { "notepad.exe" },
            ["obs studio"]      = new[] { "obs64.exe" },
            ["steam"]           = new[] { "steam.exe" },
            ["antigravity ide"] = new[] { "Antigravity IDE.exe", "Antigravity.exe" },
            ["antigravity"]     = new[] { "Antigravity IDE.exe", "Antigravity.exe" },
            ["whatsapp"]        = new[] { "WhatsApp.exe" },
        };

        // Usual install folders, plus the top of every other fixed drive (apps are often
        // installed to D:\ or E:\, e.g. "D:\Andriod Studio", "D:\Antigravity").
        private static readonly string[] InstallRoots = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs"),
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
        }.Concat(OtherFixedDrives()).ToArray();

        private static IEnumerable<string> OtherFixedDrives()
        {
            string sys = Path.GetPathRoot(Environment.SystemDirectory) ?? "C:\\";
            try
            {
                return DriveInfo.GetDrives()
                    .Where(d => d.DriveType == DriveType.Fixed && d.IsReady &&
                                !string.Equals(d.RootDirectory.FullName, sys, StringComparison.OrdinalIgnoreCase))
                    .Select(d => d.RootDirectory.FullName).ToList();
            }
            catch { return Array.Empty<string>(); }
        }

        private readonly string _storePath;
        private readonly ConcurrentDictionary<string, string> _learned = new(StringComparer.Ordinal);
        private readonly ConcurrentDictionary<string, string?> _resolved = new(StringComparer.Ordinal);
        private bool _dirty;
        private DateTime _lastSave = DateTime.MinValue;

        public AppLocator(string? storePath = null)
        {
            _storePath = storePath ?? Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "app_paths.json");
            try
            {
                if (File.Exists(_storePath))
                    foreach (var (k, v) in JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(_storePath)) ?? new())
                        if (File.Exists(v)) Learn(k, v);   // same filters as live learning
            }
            catch (Exception ex) { Console.WriteLine($"[AppLocator] Could not read {_storePath}: {ex.Message}"); }
        }

        /// <summary>Friendly-name lookup (Program sets BackgroundDataCollector.GetFriendlyAppName; tests keep the default).</summary>
        public static Func<string, Process?, string> FriendlyName { get; set; } = (name, _) => name;

        public int LearnedCount => _learned.Count;

        /// <summary>
        /// Drops learned paths whose file no longer exists (uninstalled or updated
        /// to a new folder) and clears the lookup cache, so the next
        /// <see cref="Resolve"/> reflects what is on disk now.
        /// </summary>
        public void Revalidate()
        {
            foreach (var (k, v) in _learned)
                if (!File.Exists(v) && _learned.TryRemove(k, out _)) _dirty = true;
            _resolved.Clear();
            SaveIfDirty(force: true);
        }

        private static readonly string SystemApps = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.Windows), "SystemApps");

        /// <summary>Record a name -> executable pair (used by <see cref="LearnFromRunningProcesses"/> and tests).</summary>
        public void Learn(string name, string exePath, bool overwrite = true)
        {
            string key = AppName.Normalize(name);
            // A path seen on a running window beats one read from an installer/shortcut list.
            if (!overwrite && _learned.TryGetValue(key, out var have) && File.Exists(have)) return;
            if (key.Length == 0 || string.IsNullOrEmpty(exePath)) return;
            // Shell hosts (TextInputHost, ShellExperienceHost...) are never launched by the user.
            if (exePath.StartsWith(SystemApps, StringComparison.OrdinalIgnoreCase) ||
                key.EndsWith("host") || key.EndsWith("host.exe")) return;
            if (_learned.TryGetValue(key, out var old) && string.Equals(old, exePath, StringComparison.OrdinalIgnoreCase)) return;
            _learned[key] = exePath;
            _resolved.TryRemove(key, out _);
            _dirty = true;
        }

        /// <summary>Records the executable of every windowed process (friendly name and process name).</summary>
        public DateTime LastLearnedAt { get; private set; } = DateTime.MinValue;

        public void LearnFromRunningProcesses()
        {
            LastLearnedAt = DateTime.Now;
            foreach (var p in Process.GetProcesses())
            {
                try
                {
                    if (p.MainWindowHandle == IntPtr.Zero) continue;
                    // MainModule throws for elevated processes (old games run as admin);
                    // the limited-rights query still returns their path.
                    string? exe = ImagePath(p.Id);
                    if (string.IsNullOrEmpty(exe)) continue;
                    Learn(p.ProcessName, exe);
                    Learn(FriendlyName(p.ProcessName, p), exe);
                }
                catch { /* access denied for elevated/protected processes */ }
                finally { p.Dispose(); }
            }
            SaveIfDirty();
        }

        private const uint PROCESS_QUERY_LIMITED_INFORMATION = 0x1000;
        [System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)]
        private static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
        [System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
        private static extern bool QueryFullProcessImageName(IntPtr h, uint flags, System.Text.StringBuilder buf, ref int size);
        [System.Runtime.InteropServices.DllImport("kernel32.dll")]
        private static extern bool CloseHandle(IntPtr h);

        /// <summary>Executable path of a process, also for elevated ones; null if unavailable.</summary>
        internal static string? ImagePath(int pid)
        {
            IntPtr h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid);
            if (h == IntPtr.Zero) return null;
            try
            {
                var sb = new System.Text.StringBuilder(1024);
                int size = sb.Capacity;
                return QueryFullProcessImageName(h, 0, sb, ref size) ? sb.ToString(0, size) : null;
            }
            finally { CloseHandle(h); }
        }

        /// <summary>
        /// Labels whose executable is running now, with or without a window: an app in the
        /// tray or background (Spotify, WhatsApp, Steam, Edge startup boost) is already loaded,
        /// so it must not be predicted, preloaded or offered in a toast.
        /// </summary>
        public List<string> RunningLabels(IEnumerable<string> labels)
        {
            var running = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var p in Process.GetProcesses()) { using (p) running.Add(p.ProcessName); }
            return labels.Where(l => !WindowOnlyApps.Contains(AppName.Normalize(l)) &&
                                     Resolve(l) is { } exe && running.Contains(Path.GetFileNameWithoutExtension(exe)))
                         .Distinct().ToList();
        }

        /// <summary>
        /// Apps that run hidden from boot (Edge startup boost, Steam -silent): their background
        /// process says nothing about use, so they count as open only with a visible window.
        /// </summary>
        public static readonly HashSet<string> WindowOnlyApps = new(StringComparer.Ordinal) { "edge", "steam client webhelper" };

        /// <summary>Full path of the executable for a model label, or null if it cannot be found.</summary>
        public string? Resolve(string label)
        {
            string key = AppName.Normalize(label);
            if (key.Length == 0) return null;
            if (_learned.TryGetValue(key, out var learned) && File.Exists(learned)) return learned;
            // "antigravity ide" (window description) vs "antigravity" (shortcut name), etc.
            foreach (var (k, v) in _learned)
                if (k.Length >= 4 && (key.StartsWith(k + " ") || k.StartsWith(key + " ")) && File.Exists(v)) return v;
            return _resolved.GetOrAdd(key, ResolveUncached);
        }

        private static string? ResolveUncached(string key)
        {
            var names = KnownExecutables.TryGetValue(key, out var n) ? n : new[] { key.Replace(" ", "") + ".exe" };
            foreach (var exe in names)
            {
                if (FromAppPaths(exe) is { } a) return a;
                if (FromPath(exe) is { } b) return b;
            }
            foreach (var exe in names)
                if (FromInstallRoots(exe) is { } c) return c;
            return null;
        }

        private static string? FromAppPaths(string exe)
        {
            foreach (var hive in new[] { Registry.CurrentUser, Registry.LocalMachine })
            {
                try
                {
                    using var k = hive.OpenSubKey($@"Software\Microsoft\Windows\CurrentVersion\App Paths\{exe}");
                    if (k?.GetValue(null) is string v)
                    {
                        v = Environment.ExpandEnvironmentVariables(v.Trim('"'));
                        if (File.Exists(v)) return v;
                    }
                }
                catch { }
            }
            return null;
        }

        private static string? FromPath(string exe)
        {
            var dirs = (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';', StringSplitOptions.RemoveEmptyEntries)
                .Prepend(Environment.SystemDirectory);
            foreach (var d in dirs)
            {
                try
                {
                    string p = Path.Combine(d.Trim(), exe);
                    if (File.Exists(p)) return p;
                }
                catch { }
            }
            return null;
        }

        /// <summary>Looks two levels deep under the usual install folders (e.g. Programs\Microsoft VS Code\Code.exe).</summary>
        private static string? FromInstallRoots(string exe)
        {
            foreach (var root in InstallRoots.Where(Directory.Exists))
            {
                try
                {
                    foreach (var d1 in Directory.EnumerateDirectories(root))
                    {
                        string p1 = Path.Combine(d1, exe);
                        if (File.Exists(p1)) return p1;
                        try
                        {
                            foreach (var d2 in Directory.EnumerateDirectories(d1))
                            {
                                string p2 = Path.Combine(d2, exe);
                                if (File.Exists(p2)) return p2;
                            }
                        }
                        catch { }
                    }
                }
                catch { }
            }
            return null;
        }

        private void SaveIfDirty(bool force = false)
        {
            if (!_dirty || (!force && DateTime.UtcNow - _lastSave < TimeSpan.FromMinutes(1))) return;
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(_storePath)!);
                string tmp = _storePath + ".tmp";
                File.WriteAllText(tmp, JsonSerializer.Serialize(
                    _learned.OrderBy(k => k.Key).ToDictionary(k => k.Key, k => k.Value),
                    new JsonSerializerOptions { WriteIndented = true }));
                File.Move(tmp, _storePath, overwrite: true);
                _dirty = false;
                _lastSave = DateTime.UtcNow;
            }
            catch (Exception ex) { Console.WriteLine($"[AppLocator] Save failed: {ex.Message}"); }
        }
    }
}
