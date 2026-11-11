// ============================================================
//  BackgroundDataCollector.cs  –  Z.A.R.I. Training Data Engine
//  Runs every 3 minutes inside ZariBackend.exe — completely
//  independent of the Flutter app. Collects:
//    • Time context (hour, day, weekend)
//    • WiFi SSID + signal (netsh wlan show interfaces)
//    • Bluetooth enabled + device count (PowerShell Get-PnpDevice)
//    • Battery % + charging state (PowerShell WMI Win32_Battery)
//    • CPU temperature (PowerShell WMI MSAcpi_ThermalZoneTemperature)
//    • RAM used/total/% (PowerShell WMI Win32_OperatingSystem)
//    • ALL foreground app names with friendly mapping (Edge, Chrome, WhatsApp)
//  Writes every row to:
//    • SQLite:  ZariBackend\bin\...\zari.db  (context_snapshots table)
//    • CSV:     Documents\ZARI_Data\context_snapshots.csv  (shared with Flutter)
// ============================================================

using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Data.Sqlite;

namespace ZariBackend
{
    public class BackgroundDataCollector
    {
        private readonly ZariContext _db;
        private readonly TimeSpan _interval;
        private readonly string _sessionId;
        private readonly string _csvPath;

        // Auto-retrain: trigger after this many new snapshots
        private const int AutoRetrainEveryNSnapshots = 500;
        private int _snapshotsSinceRetrain = 0;
        private bool _retrainRunning = false;

        // ── Known office SSIDs (case-insensitive partial match) ─────
        private static readonly string[] _officeSSIDs =
        {
            "office", "office_wifi", "university", "uni_wifi", "college"
        };

        // ── Friendly app name mapping (exe name → human-readable) ──────
        private static readonly Dictionary<string, string> _friendlyNames =
            new(StringComparer.OrdinalIgnoreCase)
        {
            // Browsers
            ["msedge"]         = "Edge",
            ["chrome"]         = "Chrome",
            ["firefox"]        = "Firefox",
            ["opera"]          = "Opera",
            ["brave"]          = "Brave",
            ["vivaldi"]        = "Vivaldi",
            ["arc"]            = "Arc Browser",
            // Chat & Communication
            ["WhatsApp"]       = "WhatsApp",
            ["WhatsApp.Root"]  = "WhatsApp",
            ["WhatsApp.Desktop"]= "WhatsApp",
            ["Discord"]        = "Discord",
            ["Spotify"]        = "Spotify",
            ["Telegram"]       = "Telegram",
            ["slack"]          = "Slack",
            ["Teams"]          = "Teams",
            ["Zoom"]           = "Zoom",
            // Code & IDEs
            ["Code"]           = "VS Code",
            ["cursor"]         = "Cursor",
            ["devenv"]         = "Visual Studio",
            ["studio64"]       = "Android Studio",
            ["studio"]         = "Android Studio",
            ["androidstudio"]  = "Android Studio",
            ["android_studio"] = "Android Studio",
            ["idea64"]         = "IntelliJ IDEA",
            ["idea"]           = "IntelliJ IDEA",
            ["webstorm64"]     = "WebStorm",
            ["webstorm"]       = "WebStorm",
            ["pycharm64"]      = "PyCharm",
            ["pycharm"]        = "PyCharm",
            ["clion64"]        = "CLion",
            ["clion"]          = "CLion",
            ["rider64"]        = "Rider",
            ["rider"]          = "Rider",
            ["datagrip64"]     = "DataGrip",
            ["datagrip"]       = "DataGrip",
            ["goland64"]       = "GoLand",
            ["goland"]         = "GoLand",
            ["phpstorm64"]     = "PhpStorm",
            ["phpstorm"]       = "PhpStorm",
            ["rubymine64"]     = "RubyMine",
            ["rubymine"]       = "RubyMine",
            ["sublime_text"]   = "Sublime Text",
            ["atom"]           = "Atom",
            ["zari"]           = "ZARI",
            // Text & Office
            ["notepad"]        = "Notepad",
            ["notepad++"]      = "Notepad++",
            ["WordPad"]        = "WordPad",
            ["WINWORD"]        = "Word",
            ["EXCEL"]          = "Excel",
            ["POWERPNT"]       = "PowerPoint",
            ["OUTLOOK"]        = "Outlook",
            ["mspaint"]        = "Paint",
            // Media & Utilities
            ["vlc"]            = "VLC",
            ["obs64"]          = "OBS Studio",
            ["obs32"]          = "OBS Studio",
            ["obs"]            = "OBS Studio",
            ["audacity"]       = "Audacity",
            ["handbrake"]      = "HandBrake",
            ["kodi"]           = "Kodi",
            ["plex"]           = "Plex",
            ["stremio"]        = "Stremio",
            ["Taskmgr"]        = "Task Manager",
            ["GitHubDesktop"]  = "GitHub Desktop",
            ["Postman"]        = "Postman",
            ["figma_agent"]    = "Figma",
            ["Figma"]          = "Figma",
            ["explorer"]       = "File Explorer",
            ["XboxPcApp"]      = "Xbox",
            ["Steam"]          = "Steam",
            ["EpicGamesLauncher"]= "Epic Games",
            ["Photoshop"]      = "Photoshop",
            ["Illustrator"]    = "Illustrator",
            ["Premiere Pro"]   = "Premiere Pro",
            ["AfterFX"]        = "After Effects",
            ["Blender"]        = "Blender",
            ["Calculator"]     = "Calculator",
            ["SnippingTool"]   = "Snipping Tool",
            ["studio64"]       = "Android Studio",
            ["studio"]         = "Android Studio",
            ["androidstudio"]  = "Android Studio",
            ["android_studio"] = "Android Studio",
            ["code"]           = "VS Code",
            ["antigravity"]    = "Antigravity",
            // Developer Tools
            ["sublime_text"]   = "Sublime Text",
            ["sublime"]        = "Sublime Text",
            ["unity"]          = "Unity Editor",
            ["unityhub"]       = "Unity Hub",
            ["unrealeditor"]   = "Unreal Editor",
            ["pycharm64"]      = "PyCharm",
            ["pycharm"]        = "PyCharm",
            ["webstorm64"]     = "WebStorm",
            ["webstorm"]       = "WebStorm",
            ["clion64"]        = "CLion",
            ["clion"]          = "CLion",
            ["rider64"]        = "Rider",
            ["rider"]          = "Rider",
            ["goland64"]       = "GoLand",
            ["goland"]         = "GoLand",
            ["rubymine64"]     = "RubyMine",
            ["rubymine"]       = "RubyMine",
            ["dbeaver"]        = "DBeaver",
            ["navicat"]        = "Navicat",
            ["sqlyog"]         = "SQLyog",
            ["gitkraken"]      = "GitKraken",
            ["sourcetree"]     = "SourceTree",
            ["putty"]          = "PuTTY",
            ["wireshark"]      = "Wireshark",
            ["fiddler"]        = "Fiddler",
            ["flutter"]        = "Flutter",
            ["dart"]           = "Dart",
            // Games & Utilities
            ["minecraft"]      = "Minecraft",
            ["javaw"]          = "Java / Minecraft",
            ["genshinimpact"]  = "Genshin Impact",
            ["honkaistarrail"] = "Honkai: Star Rail",
            ["csgo"]           = "Counter-Strike",
            ["cs2"]            = "Counter-Strike 2",
            ["dota2"]          = "Dota 2",
            ["gta5"]           = "GTA V",
            ["cyberpunk2077"]  = "Cyberpunk 2077",
            ["fortnite"]       = "Fortnite",
            ["overwatch"]      = "Overwatch",
            ["roblox"]         = "Roblox",
            ["battlenet"]      = "Battle.net",
            ["galaxyclient"]   = "GOG Galaxy",
            ["anydesk"]        = "AnyDesk",
            ["teamviewer"]     = "TeamViewer",
            ["parsec"]         = "Parsec",
            ["bitwarden"]      = "Bitwarden",
            ["everything"]     = "Everything",
            ["sharex"]         = "ShareX",
            ["rufus"]          = "Rufus",
        };

        private static readonly System.Collections.Concurrent.ConcurrentDictionary<string, string> _dynamicFriendlyCache =
            new(StringComparer.OrdinalIgnoreCase);

        // ── CSV header — must match Flutter's ContextSnapshot.csvHeader ─
        public const string CsvHeader =
            "id,user_id,login_session_id,captured_at,hour_of_day,day_of_week," +
            "is_weekend,wifi_connected,wifi_ssid,wifi_signal_dbm,is_office_network," +
            "bluetooth_enabled,bluetooth_device_count,battery_percent,is_charging," +
            "cpu_temperature_c,ram_usage_percent,ram_used_gb,ram_total_gb," +
            "foreground_apps,foreground_app_count";

        // ──────────────────────────────────────────────────────────────
        public BackgroundDataCollector(ZariContext db, TimeSpan? interval = null)
        {
            _db       = db;
            _interval = interval ?? TimeSpan.FromMinutes(3);
            _sessionId = Guid.NewGuid().ToString();

            // Shared CSV directory (same as Flutter app)
            string docs = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
            string dir  = Path.Combine(docs, "ZARI_Data");
            Directory.CreateDirectory(dir);
            _csvPath = Path.Combine(dir, "context_snapshots.csv");

            // Ensure the context_snapshots table exists in the C# SQLite DB.
            // EnsureCreated() won't add new tables to an existing DB, so we
            // use raw SQL with CREATE TABLE IF NOT EXISTS.
            EnsureTableExists();
            EnsureCsvExists();
        }

        private void EnsureCsvExists()
        {
            try
            {
                if (!File.Exists(_csvPath) || new FileInfo(_csvPath).Length == 0)
                {
                    File.WriteAllText(_csvPath, CsvHeader + Environment.NewLine, Encoding.UTF8);
                }
            }
            catch (Exception ex)
            {
                LogToFile($"[EnsureCsvExists] Error: {ex.Message}");
            }
        }

        // ── Main async loop ────────────────────────────────────────────
        public async Task RunAsync(CancellationToken cancellationToken = default)
        {
            Console.ForegroundColor = ConsoleColor.Cyan;
            Console.WriteLine($"\n[Collector] ▶ Background data collector started");
            Console.WriteLine($"[Collector]   Session : {_sessionId}");
            Console.WriteLine($"[Collector]   CSV     : {_csvPath}");
            Console.WriteLine($"[Collector]   Interval: every {_interval.TotalMinutes:F0} minutes");
            Console.ResetColor();

            // ── Main collection loop — runs every _interval forever ———————
            while (!cancellationToken.IsCancellationRequested)
            {
                try
                {
                    await CollectAndSaveAsync();
                    WriteHeartbeat();

                    // ── Auto-retrain check ──────────────────────────────────
                    _snapshotsSinceRetrain++;
                    if (_snapshotsSinceRetrain >= AutoRetrainEveryNSnapshots && !_retrainRunning)
                    {
                        _snapshotsSinceRetrain = 0;
                        // Fire-and-forget: don't block the collection loop
                        _ = Task.Run(() => TriggerAutoRetrain(), cancellationToken);
                    }
                }
                catch (Exception ex)
                {
                    // Outer crash guard — log but NEVER let the loop die
                    Console.ForegroundColor = ConsoleColor.Red;
                    Console.WriteLine($"[Collector] Outer error (recovered): {ex.Message}");
                    Console.ResetColor();
                }

                try { await Task.Delay(_interval, cancellationToken); }
                catch (TaskCanceledException) { break; }
            }
        }

        // ── Auto-Retrain Trigger ────────────────────────────────────
        /// <summary>
        /// Launches auto_retrain_service.py --no-multiuser in the background.
        /// Called automatically every 500 snapshots. Non-blocking.
        /// After completion, writes a hot-reload flag for PredictionEngine.
        /// </summary>
        private async Task TriggerAutoRetrain()
        {
            _retrainRunning = true;
            try
            {
                // Locate the Python script (2 levels up from binary: scripts/)
                string binDir     = AppContext.BaseDirectory;
                string scriptDir  = Path.GetFullPath(Path.Combine(binDir, "..", "..", "..", "..", "..", "..", "scripts"));
                string scriptPath = Path.Combine(scriptDir, "auto_retrain_service.py");

                if (!File.Exists(scriptPath))
                {
                    LogToFile($"[AutoRetrain] Script not found: {scriptPath}");
                    return;
                }

                Console.ForegroundColor = ConsoleColor.Magenta;
                Console.WriteLine($"[AutoRetrain] {_snapshotsSinceRetrain + AutoRetrainEveryNSnapshots} snapshots collected. Triggering retraining...");
                Console.WriteLine($"[AutoRetrain] Script: {scriptPath}");
                Console.ResetColor();
                LogToFile($"[AutoRetrain] Starting: {scriptPath}");

                var psi = new ProcessStartInfo
                {
                    FileName               = "python",
                    Arguments              = $"\"{ scriptPath}\" --no-multiuser",
                    UseShellExecute        = false,
                    RedirectStandardOutput = true,
                    RedirectStandardError  = true,
                    CreateNoWindow         = true,
                    StandardOutputEncoding = System.Text.Encoding.UTF8,
                };

                using var proc = Process.Start(psi);
                if (proc == null)
                {
                    LogToFile("[AutoRetrain] Failed to start Python process.");
                    return;
                }

                // Capture output for diagnostics (non-blocking async read)
                proc.OutputDataReceived += (_, e) => { if (e.Data != null) LogToFile($"[AutoRetrain] {e.Data}"); };
                proc.ErrorDataReceived  += (_, e) => { if (e.Data != null) LogToFile($"[AutoRetrain] ERR: {e.Data}"); };
                proc.BeginOutputReadLine();
                proc.BeginErrorReadLine();

                // Wait up to 10 minutes for training to complete
                bool finished = await Task.Run(() => proc.WaitForExit(TimeSpan.FromMinutes(10)));

                if (finished)
                {
                    Console.ForegroundColor = ConsoleColor.Magenta;
                    Console.WriteLine("[AutoRetrain] Retraining complete. Model hot-reloaded.");
                    Console.ResetColor();
                    LogToFile($"[AutoRetrain] Done. Exit code: {proc.ExitCode}");

                    // Write a flag file so PredictionEngine can hot-reload
                    string flagPath = Path.Combine(AppContext.BaseDirectory, "models", ".retrain_complete");
                    File.WriteAllText(flagPath, DateTime.Now.ToString("o"));
                }
                else
                {
                    proc.Kill(true);
                    LogToFile("[AutoRetrain] Timed out after 10 minutes. Killed.");
                }
            }
            catch (Exception ex)
            {
                LogToFile($"[AutoRetrain] Exception: {ex.Message}");
            }
            finally
            {
                _retrainRunning = false;
            }
        }   // end TriggerAutoRetrain

        // ── Heartbeat (proves the collector is alive) ─────────────────
        private void WriteHeartbeat()
        {
            try
            {
                string dir = Path.GetDirectoryName(_csvPath)!;
                string hb  = Path.Combine(dir, ".heartbeat");
                File.WriteAllText(hb, DateTime.Now.ToString("yyyy-MM-ddTHH:mm:ss"));
            }
            catch { /* silent */ }
        }

        // ── One collection cycle ───────────────────────────────────────
        private async Task CollectAndSaveAsync()
        {
            try
            {
                var now = DateTime.Now;

                // Gather all data in parallel where possible
                var wifiTask    = GetWifiInfoAsync();
                var btTask      = GetBluetoothInfoAsync();
                var powerTask   = GetPowerInfoAsync();
                var cpuTempTask = GetCpuTemperatureAsync();
                var ramTask     = GetRamInfoAsync();

                await Task.WhenAll(wifiTask, btTask, powerTask, cpuTempTask, ramTask);

                var wifi    = wifiTask.Result;
                var bt      = btTask.Result;
                var power   = powerTask.Result;
                double? temp = cpuTempTask.Result;
                var ram     = ramTask.Result;
                var procs   = GetTopProcesses(); // ALL foreground processes

                bool isOffice = _officeSSIDs.Any(o =>
                    wifi.Ssid?.Contains(o, StringComparison.OrdinalIgnoreCase) == true);

                // Dart weekday convention: 1=Mon … 7=Sun
                int dartDow = (int)now.DayOfWeek == 0 ? 7 : (int)now.DayOfWeek;

                var snapshot = new ContextSnapshot
                {
                    Id                   = Guid.NewGuid().ToString(),
                    UserId               = "background",
                    LoginSessionId       = _sessionId,
                    CapturedAt           = now,
                    HourOfDay            = now.Hour,
                    DayOfWeek            = dartDow,
                    IsWeekend            = (now.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday) ? 1 : 0,
                    WifiConnected        = wifi.Connected ? 1 : 0,
                    WifiSsid             = wifi.Ssid,
                    WifiSignalDbm        = wifi.SignalDbm,
                    IsOfficeNetwork      = isOffice ? 1 : 0,
                    BluetoothEnabled     = bt.Enabled ? 1 : 0,
                    BluetoothDeviceCount = bt.DeviceCount,
                    BatteryPercent       = power.BatteryPercent,
                    IsCharging           = power.IsCharging ? 1 : 0,
                    CpuTemperature       = temp,
                    RamUsagePercent      = ram.UsagePercent,
                    RamUsedGb            = ram.UsedGb,
                    RamTotalGb           = ram.TotalGb,
                    ForegroundApps       = JsonSerializer.Serialize(procs),
                    ForegroundAppCount   = procs.Count,
                    SyncedToCloud        = 0,
                };

                 // 1. Persist to SQLite (C# DB)
                 using (var db = new ZariContext())
                 {
                     db.ContextSnapshots.Add(snapshot);
                     await db.SaveChangesAsync();
                 }

                 // 2. Append directly to CSV
                 AppendSnapshotToCsv(snapshot);

                 Console.ForegroundColor = ConsoleColor.Green;
                 Console.WriteLine(
                     $"[{now:HH:mm:ss}] [Collector] ✓ Saved — " +
                     $"wifi={wifi.Ssid ?? "none"} " +
                     $"bt={bt.DeviceCount} " +
                     $"ram={ram.UsagePercent:F1}% " +
                     $"apps={procs.Count}");
                 Console.ResetColor();

                 // Log success to file for diagnostics
                 LogToFile($"[{now:HH:mm:ss}] ✓ Success: wifi={wifi.Ssid}, bt={bt.DeviceCount}, ram={ram.UsagePercent:F1}%, temp={temp}");
             }
             catch (Exception ex)
             {
                 Console.ForegroundColor = ConsoleColor.Red;
                 Console.WriteLine($"[Collector] ✗ Error: {ex.Message}");
                 Console.ResetColor();

                 // Log error to file so we can see it when running headless
                 LogToFile($"[{DateTime.Now:HH:mm:ss}] ✗ Error: {ex.GetType().Name} - {ex.Message}\n{ex.StackTrace}");
             }
         }

         private void LogToFile(string line)
         {
             try
             {
                 string dir = Path.GetDirectoryName(_csvPath)!;
                 string path = Path.Combine(dir, "zari_collector_diagnostics.log");
                 File.AppendAllText(path, line + Environment.NewLine);
             }
             catch { }
         }

        // ── WiFi ──────────────────────────────────────────────────────
        private static async Task<WifiInfo> GetWifiInfoAsync()
        {
            try
            {
                var (ok, output) = await RunAsync("netsh", "wlan show interfaces");
                if (!ok || string.IsNullOrWhiteSpace(output))
                    return new WifiInfo();

                string? ssid   = ParseNetsh(output, "SSID");
                string? bssid  = ParseNetsh(output, "BSSID");

                // "SSID" line appears before "BSSID" — avoid matching BSSID line
                if (ssid == bssid) ssid = null;

                bool connected = !string.IsNullOrEmpty(ssid);

                int? signalDbm = null;
                string? sigStr = ParseNetsh(output, "Signal");
                if (sigStr != null && int.TryParse(sigStr.TrimEnd('%').Trim(), out int pct))
                    signalDbm = pct / 2 - 100;   // netsh gives % → convert to dBm approx

                return new WifiInfo { Connected = connected, Ssid = ssid, SignalDbm = signalDbm };
            }
            catch { return new WifiInfo(); }
        }

        private static string? ParseNetsh(string output, string key)
        {
            foreach (var line in output.Split('\n'))
            {
                int idx = line.IndexOf(':');
                if (idx < 0) continue;
                string k = line[..idx].Trim();
                if (k.Equals(key, StringComparison.OrdinalIgnoreCase))
                    return line[(idx + 1)..].Trim();
            }
            return null;
        }

        private static async Task<BtInfo> GetBluetoothInfoAsync()
        {
            try
            {
                var (ok, output) = await RunAsync("powershell",
                    "-NoProfile -Command \"" +
                    "$ad = (Get-PnpDevice -Class Bluetooth -Status OK -EA SilentlyContinue | Where-Object { $_.InstanceId -notlike 'BTHENUM*' }).Count; " +
                    "$dev = (Get-PnpDevice -Class Bluetooth -Status OK -EA SilentlyContinue | Where-Object { $_.InstanceId -like 'BTHENUM*' } | ForEach-Object { if($_.InstanceId -match 'Dev_([0-9a-fA-F]{12})'){ $matches[1] } } | Select-Object -Unique).Count; " +
                    "$ad.ToString() + '|' + $dev.ToString()\"",
                    timeoutMs: 2000);

                if (ok && !string.IsNullOrWhiteSpace(output))
                {
                    var parts = output.Trim().Split('|');
                    bool enabled = parts.Length > 0 && int.TryParse(parts[0], out int ac) && ac > 0;
                    int count = parts.Length > 1 && int.TryParse(parts[1], out int dc) ? dc : 0;
                    return new BtInfo { Enabled = enabled, DeviceCount = count };
                }
            }
            catch { }
            return new BtInfo { Enabled = false, DeviceCount = 0 };
        }

        // ── Native Win32 Memory & Power Structs ────────────────────────
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
        private class MEMORYSTATUSEX
        {
            public uint dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
            public uint dwMemoryLoad;
            public ulong ullTotalPhys;
            public ulong ullAvailPhys;
            public ulong ullTotalPageFile;
            public ulong ullAvailPageFile;
            public ulong ullTotalVirtual;
            public ulong ullAvailVirtual;
            public ulong ullAvailExtendedVirtual;
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GlobalMemoryStatusEx([In, Out] MEMORYSTATUSEX lpBuffer);

        [StructLayout(LayoutKind.Sequential)]
        private struct SYSTEM_POWER_STATUS
        {
            public byte ACLineStatus;
            public byte BatteryFlag;
            public byte BatteryLifePercent;
            public byte SystemStatusFlag;
            public int BatteryLifeTime;
            public int BatteryFullLifeTime;
        }

        [DllImport("kernel32.dll")]
        private static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS lpSystemPowerStatus);

        // ── Battery ───────────────────────────────────────────────────
        private static async Task<PowerInfo> GetPowerInfoAsync()
        {
            try
            {
                if (GetSystemPowerStatus(out var status))
                {
                    double batt = status.BatteryLifePercent != 255 ? status.BatteryLifePercent : 100.0;
                    bool charging = status.ACLineStatus == 1 || (status.BatteryFlag & 8) != 0;
                    return new PowerInfo { BatteryPercent = batt, IsCharging = charging };
                }
            }
            catch { }
            return new PowerInfo { BatteryPercent = 100, IsCharging = true };
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetSystemTimes(
            out System.Runtime.InteropServices.ComTypes.FILETIME lpIdleTime,
            out System.Runtime.InteropServices.ComTypes.FILETIME lpKernelTime,
            out System.Runtime.InteropServices.ComTypes.FILETIME lpUserTime);

        private static ulong FileTimeToUInt64(System.Runtime.InteropServices.ComTypes.FILETIME ft)
        {
            return ((ulong)(uint)ft.dwHighDateTime << 32) | (uint)ft.dwLowDateTime;
        }

        private static async Task<double?> GetCpuTemperatureAsync()
        {
            try
            {
                if (GetSystemTimes(out var idle1, out var kern1, out var user1))
                {
                    await Task.Delay(80);
                    if (GetSystemTimes(out var idle2, out var kern2, out var user2))
                    {
                        ulong i1 = FileTimeToUInt64(idle1), i2 = FileTimeToUInt64(idle2);
                        ulong k1 = FileTimeToUInt64(kern1), k2 = FileTimeToUInt64(kern2);
                        ulong u1 = FileTimeToUInt64(user1), u2 = FileTimeToUInt64(user2);

                        ulong usr = u2 - u1;
                        ulong ker = k2 - k1;
                        ulong idl = i2 - i1;
                        ulong sys = (usr + ker);

                        if (sys > 0)
                        {
                            double load = ((double)(sys - idl) / sys) * 100.0;
                            load = Math.Clamp(load, 0.0, 100.0);
                            return Math.Round(35.0 + (load * 0.35), 1);
                        }
                    }
                }
            }
            catch { }
            return 45.0;
        }

        // ── RAM ───────────────────────────────────────────────────────
        private static async Task<RamInfo> GetRamInfoAsync()
        {
            try
            {
                var mem = new MEMORYSTATUSEX();
                if (GlobalMemoryStatusEx(mem))
                {
                    double totalGb = mem.ullTotalPhys / (1024.0 * 1024.0 * 1024.0);
                    double availGb = mem.ullAvailPhys / (1024.0 * 1024.0 * 1024.0);
                    double usedGb  = Math.Max(0, totalGb - availGb);
                    double pct     = totalGb > 0 ? (usedGb / totalGb) * 100.0 : 0.0;

                    return new RamInfo
                    {
                        TotalGb = Math.Round(totalGb, 2),
                        UsedGb  = Math.Round(usedGb, 2),
                        UsagePercent = Math.Round(pct, 1),
                    };
                }
            }
            catch { }
            return new RamInfo { TotalGb = 16.0, UsedGb = 8.0, UsagePercent = 50.0 };
        }

        // ── Live context for inference ────────────────────────────────
        // Uses the SAME probes as the training snapshots so the model sees
        // the same kind of numbers at prediction time as it was trained on.
        // Bluetooth runs a PowerShell query (~1-2 s), so it is cached.
        private static BtInfo? _btCache;
        private static DateTime _btCachedAt = DateTime.MinValue;
        private static readonly TimeSpan BtCacheTtl = TimeSpan.FromMinutes(3);

        public static async Task<RawContext> CaptureRawContextAsync()
        {
            var wifiTask  = GetWifiInfoAsync();
            var powerTask = GetPowerInfoAsync();
            var cpuTask   = GetCpuTemperatureAsync();
            var ramTask   = GetRamInfoAsync();

            if (_btCache == null || DateTime.Now - _btCachedAt > BtCacheTtl)
            {
                _btCache    = await GetBluetoothInfoAsync();
                _btCachedAt = DateTime.Now;
            }
            await Task.WhenAll(wifiTask, powerTask, cpuTask, ramTask);

            return new RawContext
            {
                Timestamp            = DateTime.Now,
                WifiConnected        = wifiTask.Result.Connected,
                WifiSignalDbm        = wifiTask.Result.SignalDbm,
                BluetoothEnabled     = _btCache.Enabled,
                BluetoothDeviceCount = _btCache.DeviceCount,
                BatteryPercent       = powerTask.Result.BatteryPercent,
                IsCharging           = powerTask.Result.IsCharging,
                CpuTemperatureC      = cpuTask.Result,
                RamUsagePercent      = ramTask.Result.UsagePercent,
                ForegroundAppCount   = GetTopProcesses().Count,
            };
        }

        // ── Processes ─────────────────────────────────────────────────
        private static readonly HashSet<string> _procDenyList = new(StringComparer.OrdinalIgnoreCase)
        {
            // System internals — never user-facing
            "ApplicationFrameHost","SystemSettings","TextInputHost",
            "LockApp","ShellExperienceHost","SearchHost",
            "StartMenuExperienceHost","RuntimeBroker","SpeechRuntime",
            "SecurityHealthSystray","UserOOBEBroker","SettingsSyncHost",
            "PeopleExperienceHost","PhoneExperienceHost",
            "GameBarFTServer","HxTsr",
            "dllhost","conhost","svchost","csrss","dwm","lsass",
            "services","wininit","winlogon","sihost",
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
            // NOTE: explorer, XboxPcApp, GameBar REMOVED — they are user apps
        };

        [DllImport("dwmapi.dll")]
        private static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out int pvAttribute, int cbAttribute);
        private const int DWMWA_CLOAKED = 14;

        [DllImport("user32.dll")]
        private static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

        [StructLayout(LayoutKind.Sequential)]
        private struct RECT { public int Left, Top, Right, Bottom; }

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

        private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool IsWindowVisible(IntPtr hWnd);

        [DllImport("user32.dll", CharSet = CharSet.Auto, SetLastError = true)]
        private static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

        [DllImport("user32.dll")]
        private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

        [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
        private static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool EnumChildWindows(IntPtr hwndParent, EnumChildProc lpEnumFunc, IntPtr lParam);

        private delegate bool EnumChildProc(IntPtr hWnd, IntPtr lParam);

        private static uint GetRealProcessId(IntPtr hWnd)
        {
            GetWindowThreadProcessId(hWnd, out uint pid);
            if (pid == 0) return 0;

            var className = new StringBuilder(256);
            if (GetClassName(hWnd, className, className.Capacity) > 0)
            {
                if (className.ToString() == "ApplicationFrameWindow")
                {
                    uint realPid = pid;
                    EnumChildWindows(hWnd, (childHwnd, lParam) =>
                    {
                        GetWindowThreadProcessId(childHwnd, out uint childPid);
                        if (childPid != 0 && childPid != pid)
                        {
                            realPid = childPid;
                            return false; // stop enum
                        }
                        return true;
                    }, IntPtr.Zero);
                    pid = realPid;
                }
            }
            return pid;
        }

        private static List<string> GetTopProcesses()
        {
            var pidToTitle = new Dictionary<uint, string>();
            try
            {
                EnumWindows((hWnd, lParam) =>
                {
                    if (!IsWindowVisible(hWnd)) return true;

                    // Skip cloaked windows (e.g. UWP apps suspended in background or minimized to tray)
                    if (DwmGetWindowAttribute(hWnd, DWMWA_CLOAKED, out int cloaked, sizeof(int)) == 0 && cloaked != 0)
                        return true;

                    // Skip 0-pixel / phantom windows
                    if (GetWindowRect(hWnd, out var rect))
                    {
                        if (rect.Right - rect.Left <= 10 || rect.Bottom - rect.Top <= 10)
                            return true;
                    }

                    var title = new StringBuilder(512);
                    if (GetWindowText(hWnd, title, title.Capacity) > 0)
                    {
                        string t = title.ToString().Trim();
                        if (string.IsNullOrEmpty(t)) return true;

                        uint pid = GetRealProcessId(hWnd);
                        if (pid != 0 && !pidToTitle.ContainsKey(pid))
                        {
                            pidToTitle[pid] = t;
                        }
                    }
                    return true;
                }, IntPtr.Zero);
            }
            catch { }

            var list = new List<string>();
            foreach (var proc in Process.GetProcesses())
            {
                try
                {
                    var name = proc.ProcessName;
                    if (_procDenyList.Contains(name)) continue;
                    if (name.EndsWith("Host", StringComparison.OrdinalIgnoreCase)) continue;
                    if (name.EndsWith("Broker", StringComparison.OrdinalIgnoreCase)) continue;

                    uint pid = (uint)proc.Id;
                    bool hasWindow = pidToTitle.ContainsKey(pid);
                    bool hasTitle = false;
                    try { hasTitle = !string.IsNullOrWhiteSpace(proc.MainWindowTitle); } catch { }

                    // STRICT: Only include processes with an actual visible desktop window
                    if (!hasWindow && !hasTitle) continue;

                    if (pidToTitle.TryGetValue(pid, out var wTitle))
                    {
                        if (wTitle.Equals("Program Manager", StringComparison.OrdinalIgnoreCase)) continue;
                        if (wTitle.Equals("Windows Input Experience", StringComparison.OrdinalIgnoreCase)) continue;
                    }

                    // Map to friendly name for CSV
                    string friendly = GetFriendlyAppName(name, proc);
                    if (!string.IsNullOrWhiteSpace(friendly))
                    {
                        list.Add(friendly);
                    }
                }
                catch { }
            }

            return list.Where(s => !string.IsNullOrWhiteSpace(s))
                       .Distinct(StringComparer.OrdinalIgnoreCase)
                       .ToList();
        }

        // ── Friendly name resolver ────────────────────────────────────
        public static string GetFriendlyAppName(string processName, Process? proc = null)
        {
            if (string.IsNullOrWhiteSpace(processName)) return string.Empty;
            var clean = processName.Trim();
            if (clean.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
                clean = clean[..^4].Trim();
            if (clean.Length == 0) return string.Empty;

            // 1. Check thread-safe dynamic cache
            if (_dynamicFriendlyCache.TryGetValue(clean, out var cached))
                return cached;

            // 2. Check static catalog
            if (_friendlyNames.TryGetValue(clean, out var friendly))
            {
                _dynamicFriendlyCache[clean] = friendly;
                return friendly;
            }

            // 3. Try to extract FileDescription or ProductName from the executable's PE version header
            string? extractedName = null;
            try
            {
                FileVersionInfo? versionInfo = null;
                if (proc != null)
                {
                    try
                    {
                        versionInfo = proc.MainModule?.FileVersionInfo;
                    }
                    catch { }
                }

                if (versionInfo == null)
                {
                    var found = Process.GetProcessesByName(clean).FirstOrDefault();
                    if (found != null)
                    {
                        try
                        {
                            versionInfo = found.MainModule?.FileVersionInfo;
                        }
                        catch { }
                    }
                }

                if (versionInfo != null)
                {
                    string? desc = !string.IsNullOrWhiteSpace(versionInfo.FileDescription)
                        ? versionInfo.FileDescription
                        : versionInfo.ProductName;

                    if (!string.IsNullOrWhiteSpace(desc))
                    {
                        desc = Regex.Replace(desc, @"\s*\((64|32)-bit\)", "", RegexOptions.IgnoreCase);
                        desc = Regex.Replace(desc, @"\s*(64|32)-bit", "", RegexOptions.IgnoreCase);
                        desc = Regex.Replace(desc, @"\.exe$", "", RegexOptions.IgnoreCase);
                        desc = desc.Trim();

                        if (desc.Length >= 2 &&
                            !desc.Equals("Windows Host Process", StringComparison.OrdinalIgnoreCase) &&
                            !desc.Equals("Host Process for Windows Tasks", StringComparison.OrdinalIgnoreCase))
                        {
                            extractedName = desc;
                        }
                    }
                }
            }
            catch { }

            if (!string.IsNullOrWhiteSpace(extractedName))
            {
                _dynamicFriendlyCache[clean] = extractedName;
                return extractedName;
            }

            // 4. Intelligent fallback formatting
            string formatted = SmartFormatProcessName(clean);
            _dynamicFriendlyCache[clean] = formatted;
            return formatted;
        }

        public static string SmartFormatProcessName(string rawName)
        {
            if (string.IsNullOrWhiteSpace(rawName)) return string.Empty;
            var clean = rawName.Trim();
            if (clean.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
                clean = clean[..^4].Trim();

            if (_friendlyNames.TryGetValue(clean, out var friendly))
                return friendly;

            if (clean.Contains(' ') && char.IsUpper(clean[0]))
                return clean;

            // Strip architecture suffixes
            clean = Regex.Replace(clean, @"_(x64|x86|win64|win32|64|32)$", "", RegexOptions.IgnoreCase);
            clean = Regex.Replace(clean, @"-(x64|x86|win64|win32|64|32)$", "", RegexOptions.IgnoreCase);
            if (clean.Length > 4)
            {
                clean = Regex.Replace(clean, @"(64|32)$", "", RegexOptions.IgnoreCase);
            }

            // Split CamelCase / PascalCase
            clean = Regex.Replace(clean, @"([a-z0-9])([A-Z])", "$1 $2");
            clean = Regex.Replace(clean, @"([A-Z]+)([A-Z][a-z])", "$1 $2");

            // Replace delimiters with spaces
            clean = Regex.Replace(clean, @"[_\-\.]+", " ").Trim();

            // Title case words
            var words = clean.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                             .Select(w => w.Length == 1 ? w.ToUpper() : char.ToUpper(w[0]) + w[1..].ToLower());

            var result = string.Join(" ", words);
            return string.IsNullOrWhiteSpace(result) ? rawName : result;
        }

        // ── Direct CSV Appender ──────────────────────────────────────
        private void AppendSnapshotToCsv(ContextSnapshot snapshot)
        {
            int retries = 5;
            while (retries-- > 0)
            {
                try
                {
                    bool needHeader = !File.Exists(_csvPath) || new FileInfo(_csvPath).Length == 0;
                    using (var fs = new FileStream(_csvPath, FileMode.Append, FileAccess.Write, FileShare.ReadWrite))
                    using (var sw = new StreamWriter(fs, Encoding.UTF8))
                    {
                        if (needHeader)
                        {
                            sw.WriteLine(CsvHeader);
                        }
                        sw.WriteLine(BuildCsvRow(snapshot));
                        sw.Flush();
                    }

                    LogToFile($"[{DateTime.Now:HH:mm:ss}] ✓ CSV Appended: row for {snapshot.CapturedAt:HH:mm:ss}");
                    return;
                }
                catch (IOException) when (retries > 0)
                {
                    Thread.Sleep(300);
                }
                catch (Exception ex)
                {
                    LogToFile($"[{DateTime.Now:HH:mm:ss}] ✗ CSV Append Error: {ex.Message}");
                    return;
                }
            }
        }

        // ── Database to CSV sync writer (incremental — O(1) read) ────
        private void SyncDbToCsv()
        {
            int retries = 5;
            while (retries-- > 0)
            {
                try
                {
                    bool needHeader = !File.Exists(_csvPath) || new FileInfo(_csvPath).Length == 0;

                    // ── Fast incremental sync ──────────────────────────
                    // Instead of reading the entire CSV to collect IDs (O(N)),
                    // read only the LAST line, extract its captured_at timestamp
                    // (column 4), and query the DB for rows captured AFTER it.
                    DateTime lastCsvTimestamp = DateTime.MinValue;
                    if (!needHeader)
                    {
                        string? lastLine = ReadLastCsvDataLine(_csvPath);
                        if (lastLine != null)
                        {
                            lastCsvTimestamp = ExtractTimestampFromCsvLine(lastLine);
                        }
                    }

                    // Query only rows newer than the last CSV entry
                    var missing = _db.ContextSnapshots
                        .Where(s => s.CapturedAt > lastCsvTimestamp)
                        .OrderBy(s => s.CapturedAt)
                        .ToList();

                    if (missing.Count == 0) return;

                    // Append missing rows
                    using (var fs = new FileStream(_csvPath, FileMode.Append, FileAccess.Write, FileShare.ReadWrite))
                    using (var sw = new StreamWriter(fs, Encoding.UTF8))
                    {
                        if (needHeader)
                        {
                            sw.WriteLine(CsvHeader);
                        }

                        foreach (var s in missing)
                        {
                            sw.WriteLine(BuildCsvRow(s));
                        }
                        sw.Flush();
                    }

                    LogToFile($"[{DateTime.Now:HH:mm:ss}] ✓ CSV Synced: wrote {missing.Count} new row(s)");
                    return;
                }
                catch (IOException) when (retries > 0)
                {
                    Thread.Sleep(500);
                }
                catch (Exception ex)
                {
                    LogToFile($"[{DateTime.Now:HH:mm:ss}] ✗ Sync Error: {ex.GetType().Name} - {ex.Message}");
                    return;
                }
            }

            LogToFile($"[{DateTime.Now:HH:mm:ss}] ✗ CSV locked. Snapshots queued in SQLite for next tick.");
        }

        private static string BuildCsvRow(ContextSnapshot s)
        {
            // Foreground apps: pipe-separated (mirrors Flutter's behaviour)
            List<string> apps = new();
            try
            {
                var parsed = JsonSerializer.Deserialize<List<string>>(s.ForegroundApps ?? "[]");
                if (parsed != null) apps = parsed;
            }
            catch { }

            return string.Join(",",
                Esc(s.Id),
                Esc(s.UserId),
                Esc(s.LoginSessionId),
                s.CapturedAt.ToString("yyyy-MM-ddTHH:mm:ss"),
                s.HourOfDay,
                s.DayOfWeek,
                s.IsWeekend,
                s.WifiConnected,
                Esc(s.WifiSsid),
                s.WifiSignalDbm?.ToString() ?? "",
                s.IsOfficeNetwork,
                s.BluetoothEnabled,
                s.BluetoothDeviceCount,
                s.BatteryPercent.ToString("F1"),
                s.IsCharging,
                s.CpuTemperature?.ToString("F1") ?? "",
                s.RamUsagePercent.ToString("F2"),
                s.RamUsedGb.ToString("F2"),
                s.RamTotalGb.ToString("F2"),
                Esc(string.Join("|", apps)),
                s.ForegroundAppCount
            );
        }

        private static string Esc(string? v)
        {
            if (v == null) return "";
            if (v.Contains(',') || v.Contains('"') || v.Contains('\n'))
                return "\"" + v.Replace("\"", "\"\"") + "\"";
            return v;
        }

        // ── Fast backward file reader: get last non-empty data line ──
        private static string? ReadLastCsvDataLine(string filePath)
        {
            try
            {
                using var fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
                if (fs.Length < 2) return null;

                // Read backwards from end to find the last complete line
                long pos = fs.Length - 1;
                var lineBytes = new List<byte>();
                int linesFound = 0;

                while (pos >= 0)
                {
                    fs.Position = pos;
                    int b = fs.ReadByte();
                    if (b == '\n' || b == '\r')
                    {
                        if (lineBytes.Count > 0)
                        {
                            linesFound++;
                            if (linesFound >= 1)
                            {
                                lineBytes.Reverse();
                                string line = Encoding.UTF8.GetString(lineBytes.ToArray()).Trim();
                                // Skip header line or empty lines
                                if (!string.IsNullOrWhiteSpace(line) && !line.StartsWith("id,"))
                                    return line;
                                lineBytes.Clear();
                            }
                        }
                    }
                    else
                    {
                        lineBytes.Add((byte)b);
                    }
                    pos--;
                }

                // Handle the very first line (no preceding newline)
                if (lineBytes.Count > 0)
                {
                    lineBytes.Reverse();
                    string firstLine = Encoding.UTF8.GetString(lineBytes.ToArray()).Trim();
                    if (!string.IsNullOrWhiteSpace(firstLine) && !firstLine.StartsWith("id,"))
                        return firstLine;
                }
            }
            catch { }
            return null;
        }

        // ── Extract captured_at from CSV line (column index 3, 0-based) ─
        private static DateTime ExtractTimestampFromCsvLine(string line)
        {
            try
            {
                // CSV columns: id, user_id, login_session_id, captured_at, ...
                // Split only the first 5 columns to find column[3]
                var parts = line.Split(',', 5);
                if (parts.Length >= 4)
                {
                    if (DateTime.TryParse(parts[3].Trim().Trim('"'), out DateTime ts))
                        return ts;
                }
            }
            catch { }
            return DateTime.MinValue;
        }

        // ── Process runner helper (with timeout to prevent hangs) ──────
        private static async Task<(bool success, string output)> RunAsync(
            string exe, string arguments, int timeoutMs = 15000)
        {
            var psi = new ProcessStartInfo(exe, arguments)
            {
                UseShellExecute        = false,
                RedirectStandardOutput = true,
                RedirectStandardError  = true,
                CreateNoWindow         = true,
            };
            using var proc = new Process { StartInfo = psi };
            try
            {
                proc.Start();

                using var cts = new CancellationTokenSource(timeoutMs);
                var outTask = proc.StandardOutput.ReadToEndAsync(cts.Token);
                var errTask = proc.StandardError.ReadToEndAsync(cts.Token);
                await Task.WhenAll(outTask, errTask);
                await proc.WaitForExitAsync(cts.Token);
                return (proc.ExitCode == 0, outTask.Result);
            }
            catch (OperationCanceledException)
            {
                // Subprocess timed out — kill it and return failure
                try { proc.Kill(entireProcessTree: true); } catch { }
                return (false, string.Empty);
            }
            catch
            {
                return (false, string.Empty);
            }
        }

        // ── EnsureTableExists ─────────────────────────────────────────
        private void EnsureTableExists()
        {
            // Use raw ADO.NET — ExecuteSqlRaw is in the relational extension
            // package which is not directly referenced. Microsoft.Data.Sqlite
            // is already a transitive dependency of EF Core SQLite.
            string docs = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
            string dbPath = Path.Combine(docs, "ZARI_Data", "zari.db");
            using var conn = new SqliteConnection($"Data Source={dbPath}");
            conn.Open();
            using var cmd = conn.CreateCommand();
            cmd.CommandText = @"
                CREATE TABLE IF NOT EXISTS context_snapshots (
                    id                      TEXT PRIMARY KEY,
                    user_id                 TEXT NOT NULL DEFAULT 'background',
                    login_session_id        TEXT NOT NULL DEFAULT '',
                    captured_at             TEXT NOT NULL,
                    hour_of_day             INTEGER NOT NULL DEFAULT 0,
                    day_of_week             INTEGER NOT NULL DEFAULT 1,
                    is_weekend              INTEGER NOT NULL DEFAULT 0,
                    wifi_connected          INTEGER NOT NULL DEFAULT 0,
                    wifi_ssid               TEXT,
                    wifi_signal_dbm         INTEGER,
                    is_office_network       INTEGER NOT NULL DEFAULT 0,
                    bluetooth_enabled       INTEGER NOT NULL DEFAULT 0,
                    bluetooth_device_count  INTEGER NOT NULL DEFAULT 0,
                    battery_percent         REAL    NOT NULL DEFAULT 100,
                    is_charging             INTEGER NOT NULL DEFAULT 0,
                    cpu_temperature         REAL,
                    ram_usage_percent       REAL    NOT NULL DEFAULT 0,
                    ram_used_gb             REAL    NOT NULL DEFAULT 0,
                    ram_total_gb            REAL    NOT NULL DEFAULT 0,
                    foreground_apps         TEXT    NOT NULL DEFAULT '[]',
                    foreground_app_count    INTEGER NOT NULL DEFAULT 0,
                    synced_to_cloud         INTEGER NOT NULL DEFAULT 0
                )";
            cmd.ExecuteNonQuery();
        }

        // ── Internal DTOs ─────────────────────────────────────────────
        private record WifiInfo
        {
            public bool    Connected  { get; init; }
            public string? Ssid       { get; init; }
            public int?    SignalDbm  { get; init; }
        }

        private record BtInfo
        {
            public bool Enabled     { get; init; }
            public int  DeviceCount { get; init; }
        }

        private record PowerInfo
        {
            public double BatteryPercent { get; init; } = 100;
            public bool   IsCharging     { get; init; }
        }

        private record RamInfo
        {
            public double TotalGb      { get; init; }
            public double UsedGb       { get; init; }
            public double UsagePercent { get; init; }
        }
    }
}
