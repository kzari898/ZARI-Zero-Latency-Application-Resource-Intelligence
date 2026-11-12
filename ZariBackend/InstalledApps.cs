// ============================================================
//  InstalledApps.cs
//  Scans the PC for installed apps so the model never predicts, and
//  the engine never preloads, an app that is no longer installed.
//
//  Sources (no admin rights needed):
//    - Start-menu shortcuts (.lnk, all users + current user) -> target exe
//    - "Uninstall" registry keys (HKLM, HKLM\WOW6432Node, HKCU)
//    - Store / MSIX packages (AppModel repository) -> AppxManifest exe
//
//  Every model label gets a status:
//    installed   – an executable exists, or the app is in the inventory
//    uninstalled – it WAS installed on an earlier scan and is now gone
//    not_found   – never located (helper processes like "steam client
//                  webhelper"); not preloadable, but its training data is
//                  kept in case the scan simply cannot see it
//
//  Written to Documents\ZARI_Data\installed_apps.json. The retrain script
//  drops rows of "uninstalled" apps; the engine excludes uninstalled and
//  not_found apps from predictions and triggers a retrain when a model app
//  is uninstalled. New installs are logged; they enter the model once used.
// ============================================================

using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Win32;

namespace ZariBackend
{
    public sealed class InstalledApp
    {
        [JsonPropertyName("name")]   public string Name { get; set; } = "";
        [JsonPropertyName("exe")]    public string? Exe { get; set; }
        [JsonPropertyName("source")] public string Source { get; set; } = "";
    }

    public sealed class LabelStatus
    {
        public const string Installed = "installed", Uninstalled = "uninstalled", NotFound = "not_found";
        [JsonPropertyName("status")]       public string Status { get; set; } = NotFound;
        [JsonPropertyName("exe")]          public string? Exe { get; set; }
        [JsonPropertyName("since")]        public DateTime Since { get; set; }
        [JsonPropertyName("last_seen_at")] public DateTime? LastSeenAt { get; set; }
    }

    public sealed class AppChange
    {
        [JsonPropertyName("at")]     public DateTime At { get; set; }
        [JsonPropertyName("app")]    public string App { get; set; } = "";
        [JsonPropertyName("change")] public string Change { get; set; } = "";   // installed | uninstalled
    }

    public sealed record ScanReport(int InventoryCount, IReadOnlyList<string> Added, IReadOnlyList<string> Removed,
                                    IReadOnlyList<string> NewlyUninstalledLabels, TimeSpan Elapsed);

    public sealed class InstalledApps
    {
        private const int MaxChanges = 200;
        private readonly string _path;
        private State _state = new();

        public InstalledApps(string? path = null)
        {
            _path = path ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
                                         "ZARI_Data", "installed_apps.json");
            try
            {
                if (File.Exists(_path)) _state = JsonSerializer.Deserialize<State>(File.ReadAllText(_path)) ?? new();
            }
            catch (Exception ex) { Console.WriteLine($"[InstalledApps] Could not read {_path}: {ex.Message}"); }
        }

        public DateTime? LastScan => _state.ScannedAt == default ? null : _state.ScannedAt;
        public IReadOnlyDictionary<string, LabelStatus> Labels => _state.Labels;
        public IReadOnlyList<AppChange> Changes => _state.Changes;

        /// <summary>Labels that must not be predicted or preloaded (uninstalled or never found).</summary>
        public HashSet<string> Unavailable => _state.Labels
            .Where(kv => kv.Value.Status != LabelStatus.Installed).Select(kv => kv.Key).ToHashSet();

        public HashSet<string> Uninstalled => _state.Labels
            .Where(kv => kv.Value.Status == LabelStatus.Uninstalled).Select(kv => kv.Key).ToHashSet();

        /// <summary>Scans the PC and updates every model label's status.</summary>
        public ScanReport Scan(IEnumerable<string> modelLabels, AppLocator locator, DateTime? now = null)
        {
            var sw = System.Diagnostics.Stopwatch.StartNew();
            var inventory = ScanInventory();
            var r = Apply(inventory, modelLabels, locator, now ?? DateTime.Now);
            return r with { Elapsed = sw.Elapsed };   // include the disk/registry scan itself
        }

        /// <summary>Updates state from an inventory (pure apart from the locator; used by tests).</summary>
        internal ScanReport Apply(List<InstalledApp> inventory, IEnumerable<string> modelLabels, AppLocator locator, DateTime now)
        {
            var sw = System.Diagnostics.Stopwatch.StartNew();
            locator.Revalidate();
            foreach (var app in inventory.Where(a => a.Exe != null))
            {
                locator.Learn(app.Name, app.Exe!, overwrite: false);
                locator.Learn(Path.GetFileNameWithoutExtension(app.Exe!), app.Exe!, overwrite: false);
            }

            var names    = inventory.Select(a => AppName.Normalize(a.Name)).Where(n => n.Length > 0).ToHashSet();
            var previous = _state.Inventory.ToHashSet();
            var added    = _state.ScannedAt == default ? new List<string>() : names.Except(previous).OrderBy(n => n).ToList();
            var removed  = _state.ScannedAt == default ? new List<string>() : previous.Except(names).OrderBy(n => n).ToList();
            foreach (var a in added)   AddChange(now, a, "installed");
            foreach (var r in removed) AddChange(now, r, "uninstalled");

            var newlyGone = new List<string>();
            foreach (var label in modelLabels.Select(AppName.Normalize).Where(l => l.Length > 0).Distinct())
            {
                string? exe = locator.Resolve(label);
                bool present = exe != null || names.Contains(label) || names.Any(n => n.StartsWith(label + " "));
                _state.Labels.TryGetValue(label, out var old);

                string status = present ? LabelStatus.Installed
                    : old is { Status: LabelStatus.Installed or LabelStatus.Uninstalled } ? LabelStatus.Uninstalled
                    : LabelStatus.NotFound;

                if (old?.Status == LabelStatus.Installed && status == LabelStatus.Uninstalled)
                {
                    newlyGone.Add(label);
                    if (!removed.Contains(label)) AddChange(now, label, "uninstalled");   // logged once
                }
                _state.Labels[label] = new LabelStatus
                {
                    Status = status,
                    Exe = exe ?? old?.Exe,
                    Since = old?.Status == status ? old.Since : now,
                    LastSeenAt = present ? now : old?.LastSeenAt,
                };
            }

            _state.Inventory = names.OrderBy(n => n).ToList();
            _state.Apps = inventory.OrderBy(a => a.Name, StringComparer.OrdinalIgnoreCase).ToList();
            _state.ScannedAt = now;
            Save();
            return new ScanReport(names.Count, added, removed, newlyGone, sw.Elapsed);
        }

        private void AddChange(DateTime at, string app, string change)
        {
            _state.Changes.Add(new AppChange { At = at, App = app, Change = change });
            if (_state.Changes.Count > MaxChanges) _state.Changes.RemoveRange(0, _state.Changes.Count - MaxChanges);
        }

        // ── Inventory ────────────────────────────────────────────

        public static List<InstalledApp> ScanInventory()
        {
            var list = new List<InstalledApp>();
            try { list.AddRange(FromStartMenu()); } catch (Exception ex) { Console.WriteLine($"[InstalledApps] Start menu: {ex.Message}"); }
            try { list.AddRange(FromUninstallKeys()); } catch (Exception ex) { Console.WriteLine($"[InstalledApps] Registry: {ex.Message}"); }
            try { list.AddRange(FromStorePackages()); } catch (Exception ex) { Console.WriteLine($"[InstalledApps] Store: {ex.Message}"); }
            // One entry per name; prefer one that has an executable.
            return list.Where(a => !string.IsNullOrWhiteSpace(a.Name))
                       .GroupBy(a => AppName.Normalize(a.Name))
                       .Select(g => g.FirstOrDefault(a => a.Exe != null) ?? g.First())
                       .ToList();
        }

        private static IEnumerable<InstalledApp> FromStartMenu()
        {
            var roots = new[]
            {
                Environment.GetFolderPath(Environment.SpecialFolder.CommonStartMenu),
                Environment.GetFolderPath(Environment.SpecialFolder.StartMenu),
            };
            foreach (var root in roots.Where(Directory.Exists))
            {
                foreach (var lnk in Directory.EnumerateFiles(root, "*.lnk", SearchOption.AllDirectories))
                {
                    string name = Path.GetFileNameWithoutExtension(lnk);
                    if (IsNoise(name)) continue;
                    string? target = ShortcutTarget(lnk);
                    if (target == null || !target.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) || !File.Exists(target)) continue;
                    if (IsNoise(Path.GetFileNameWithoutExtension(target))) continue;
                    yield return new InstalledApp { Name = name, Exe = target, Source = "start_menu" };
                }
            }
        }

        private static IEnumerable<InstalledApp> FromUninstallKeys()
        {
            var keys = new (RegistryKey Hive, string Path)[]
            {
                (Registry.LocalMachine, @"Software\Microsoft\Windows\CurrentVersion\Uninstall"),
                (Registry.LocalMachine, @"Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"),
                (Registry.CurrentUser,  @"Software\Microsoft\Windows\CurrentVersion\Uninstall"),
            };
            foreach (var (hive, path) in keys)
            {
                using var root = hive.OpenSubKey(path);
                if (root == null) continue;
                foreach (var sub in root.GetSubKeyNames())
                {
                    using var k = root.OpenSubKey(sub);
                    if (k?.GetValue("DisplayName") is not string name || IsNoise(name)) continue;
                    if (k.GetValue("SystemComponent") is int sc && sc == 1) continue;
                    string? exe = null;
                    if (k.GetValue("DisplayIcon") is string icon)
                    {
                        string p = icon.Split(',')[0].Trim().Trim('"');
                        if (p.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) && File.Exists(p) &&
                            !Path.GetFileName(p).StartsWith("unins", StringComparison.OrdinalIgnoreCase)) exe = p;
                    }
                    // No icon path: look in the install folder for an exe named like the app.
                    if (exe == null && k.GetValue("InstallLocation") is string loc && loc.Length > 0 && Directory.Exists(loc.Trim('"')))
                    {
                        string first = name.Split(' ', '(')[0].ToLowerInvariant();
                        try
                        {
                            exe = Directory.GetFiles(loc.Trim('"'), "*.exe")
                                .FirstOrDefault(f => Path.GetFileNameWithoutExtension(f).ToLowerInvariant().StartsWith(first) &&
                                                     !IsHelperExe(Path.GetFileNameWithoutExtension(f)));
                        }
                        catch { }
                    }
                    yield return new InstalledApp { Name = name, Exe = exe, Source = "registry" };
                }
            }
        }

        private static IEnumerable<InstalledApp> FromStorePackages()
        {
            using var repo = Registry.CurrentUser.OpenSubKey(
                @"Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages");
            if (repo == null) yield break;
            foreach (var full in repo.GetSubKeyNames())
            {
                using var k = repo.OpenSubKey(full);
                if (k?.GetValue("PackageRootFolder") is not string dir || !Directory.Exists(dir)) continue;
                if (dir.Contains(@"\SystemApps\", StringComparison.OrdinalIgnoreCase)) continue;
                string manifest = Path.Combine(dir, "AppxManifest.xml");
                if (!File.Exists(manifest)) continue;
                System.Xml.Linq.XDocument doc;
                try { doc = System.Xml.Linq.XDocument.Load(manifest); } catch { continue; }
                foreach (var app in doc.Descendants().Where(e => e.Name.LocalName == "Application"))
                {
                    string? exe = (string?)app.Attribute("Executable");
                    if (exe == null || !exe.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) continue;
                    bool helper = IsHelperExe(Path.GetFileNameWithoutExtension(exe));   // SpotifyMigrator.exe etc.
                    var visual = app.Descendants().FirstOrDefault(e => e.Name.LocalName == "VisualElements");
                    if ((string?)visual?.Attribute("AppListEntry") == "none") continue;
                    string? name = (string?)visual?.Attribute("DisplayName");
                    if (name == null || name.StartsWith("ms-resource:")) name = full.Split('_')[0].Split('.').Last();
                    string path = Path.Combine(dir, exe);
                    if (IsNoise(name) || !File.Exists(path)) continue;
                    // A helper exe still proves the app is installed; it is just not the one to warm.
                    yield return new InstalledApp { Name = name, Exe = helper ? null : path, Source = "store" };
                }
            }
        }

        private static bool IsHelperExe(string exeName)
        {
            string n = exeName.ToLowerInvariant();
            return n.Contains("migrator") || n.Contains("updater") || n.Contains("crash") || n.Contains("helper") ||
                   n.Contains("installer") || n.Contains("setup") || n.Contains("launcherhelper");
        }

        private static bool IsNoise(string name)
        {
            string n = name.ToLowerInvariant();
            return n.Contains("uninstall") || n.Contains("readme") || n.Contains("help") || n.Contains("documentation") ||
                   n.Contains("release notes") || n.Contains("website") || n.Contains("redistributable") ||
                   n.StartsWith("microsoft visual c++") || n.Contains("runtime") || n.Contains("update health") ||
                   n.Contains("sdk") || n.Contains("driver");
        }

        // ── .lnk target (IShellLinkW) ────────────────────────────

        [ComImport, Guid("00021401-0000-0000-C000-000000000046")] private class CShellLink { }

        [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
        private interface IShellLinkW
        {
            void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder pszFile, int cch, IntPtr pfd, uint fFlags);
        }

        internal static string? ShortcutTarget(string lnk)
        {
            try
            {
                var link = new CShellLink();
                ((IPersistFile)link).Load(lnk, 0);
                var sb = new StringBuilder(520);
                ((IShellLinkW)link).GetPath(sb, sb.Capacity, IntPtr.Zero, 0);
                Marshal.FinalReleaseComObject(link);
                string t = Environment.ExpandEnvironmentVariables(sb.ToString());
                return t.Length > 0 ? t : null;
            }
            catch { return null; }
        }

        // ── Persistence ──────────────────────────────────────────

        private sealed class State
        {
            [JsonPropertyName("scanned_at")] public DateTime ScannedAt { get; set; }
            [JsonPropertyName("labels")]     public Dictionary<string, LabelStatus> Labels { get; set; } = new();
            [JsonPropertyName("changes")]    public List<AppChange> Changes { get; set; } = new();
            [JsonPropertyName("inventory")]  public List<string> Inventory { get; set; } = new();
            [JsonPropertyName("apps")]       public List<InstalledApp> Apps { get; set; } = new();
        }

        private void Save()
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
                string tmp = _path + ".tmp";
                File.WriteAllText(tmp, JsonSerializer.Serialize(_state, new JsonSerializerOptions { WriteIndented = true }));
                File.Move(tmp, _path, overwrite: true);
            }
            catch (Exception ex) { Console.WriteLine($"[InstalledApps] Save failed: {ex.Message}"); }
        }
    }
}
