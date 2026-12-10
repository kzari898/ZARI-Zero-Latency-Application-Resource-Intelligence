// ============================================================
//  EngineStatus.cs
//  Live state of the background engine for the Flutter app, written every
//  tick to Documents\ZARI_Data\engine_status.json (temp file + rename).
//
//  This is the link from the engine back to the UI:
//    - pipeline tracker (prediction -> preload -> launch, spec FR7.1)
//    - real CPU temperature / battery for the Safety Monitor
//    - "RAM Managed" (FR2.1), live hit rate, forest vs network health
//    - location status (FR3.2), audio device, installed-apps status, game
// ============================================================

using System.Text.Json;
using System.Text.Json.Serialization;

namespace ZariBackend
{
    public sealed class EngineStatus
    {
        private DateTime _now;
        private TimeSpan _interval;
        private bool _green;

        public string? ActiveApp { get; set; }
        public List<string> OpenApps { get; set; } = new();
        public AudioDevice? Audio { get; set; }
        public string? Game { get; set; }
        /// <summary>SRS user class from zari_settings.json (general | developer | gamer); kept across ticks.</summary>
        public string UserRole { get; set; } = "general";
        public string? Blocked { get; set; }
        public string? SafetyReason { get; set; }
        public PredictionResult? Prediction { get; set; }
        public PreloadPlan? Plan { get; set; }
        public List<WarmResult>? Warm { get; set; }

        /// <summary>Starts a new tick (keeps nothing from the previous one).</summary>
        public void Reset(DateTime now, TimeSpan interval, bool green)
        {
            _now = now; _interval = interval; _green = green;
            ActiveApp = null; OpenApps = new(); Audio = null; Game = null; Blocked = null;
            SafetyReason = null; Prediction = null; Plan = null; Warm = null;
        }

        public void Write(string path, ResourceSafetyGuard safety, (double? Percent, bool OnAc) battery,
                          (int Hits, int Misses, double? Rate) hitRate, ModelHealth health, LocationReading? location,
                          InstalledApps installed, long warmedBytes, long freedBytes, int zombies, string model, double engineCpuPct)
        {
            var warmByApp = (Warm ?? new()).ToDictionary(w => w.App, w => w);
            var doc = new Dictionary<string, object?>
            {
                ["updated_at"]    = _now,
                ["pid"]           = Environment.ProcessId,
                ["poll_seconds"]  = _interval.TotalSeconds,
                ["green_mode"]    = _green,
                ["user_role"]     = UserRole,
                ["engine_cpu_percent"] = Math.Round(engineCpuPct, 2),
                ["active_app"]    = ActiveApp,
                ["open_apps"]     = OpenApps,
                ["blocked"]       = Blocked,
                ["safety"] = new Dictionary<string, object?>
                {
                    ["ok"]                 = SafetyReason == null,
                    ["reason"]             = SafetyReason,
                    ["cpu_temp_c"]         = safety.CpuTemperatureC,
                    ["temp_threshold_c"]   = safety.MaxCpuTemperatureC,
                    ["battery_pct"]        = battery.Percent,
                    ["on_ac"]              = battery.OnAc,
                    ["battery_threshold"]  = safety.MinBatteryPercent,
                },
                ["prediction"] = Prediction == null ? null : new Dictionary<string, object?>
                {
                    ["app"]        = Prediction.PredictedApp,
                    ["confidence"] = Math.Round(Prediction.ConfidenceScore, 4),
                    ["model"]      = Prediction.Model.ToString(),
                    ["verifier"]   = Prediction.VerifierApp,
                    ["agreed"]     = Prediction.Verified,
                    ["top"]        = Prediction.Top.Select(t => new { app = t.App, p = Math.Round(t.P, 4) }).ToList(),
                },
                ["preloads"] = (Plan?.Picks ?? Array.Empty<PreloadPick>()).Select(p =>
                {
                    warmByApp.TryGetValue(p.App, out var w);
                    return new Dictionary<string, object?>
                    {
                        ["app"]         = p.App,
                        ["source"]      = p.Source.ToString().ToLowerInvariant(),
                        ["probability"] = Math.Round(p.Probability, 4),
                        ["state"]       = w == null ? (Blocked != null ? "blocked" : "planned")
                                        : w.Warmed ? "warmed" : w.Skipped == "already warm" ? "warm" : "skipped",
                        ["detail"]      = w?.Skipped ?? (w != null ? $"{w.Bytes / 1048576.0:F0} MB in {w.Elapsed.TotalMilliseconds:F0} ms" : null),
                    };
                }).ToList(),
                ["ram_managed_today"] = new Dictionary<string, object?>
                {
                    ["warmed_mb"]       = Math.Round(warmedBytes / 1048576.0, 1),
                    ["freed_mb"]        = Math.Round(freedBytes / 1048576.0, 1),
                    ["zombies_killed"]  = zombies,
                },
                ["hit_rate_7d"] = new Dictionary<string, object?>
                {
                    ["hits"] = hitRate.Hits, ["misses"] = hitRate.Misses,
                    ["rate"] = hitRate.Rate is double r ? Math.Round(r, 4) : null,
                },
                ["model"] = model,
                ["model_health"] = new Dictionary<string, object?>
                {
                    ["primary"] = health.Primary,
                    ["forest"]  = Stats(health.Stats(ModelHealth.Forest)),
                    ["network"] = Stats(health.Stats(ModelHealth.Network)),
                },
                ["location"] = location == null ? null : new Dictionary<string, object?>
                {
                    ["status"] = location.Status, ["lat"] = location.Latitude, ["lon"] = location.Longitude, ["at"] = location.At,
                },
                ["audio"] = Audio == null ? null : new Dictionary<string, object?>
                {
                    ["device"] = Audio.Name, ["headphones"] = Audio.LooksLikeHeadphones,
                },
                ["game"] = Game,
                ["installed"] = new Dictionary<string, object?>
                {
                    ["scanned_at"]  = installed.LastScan,
                    ["unavailable"] = installed.Unavailable.OrderBy(x => x).ToList(),
                },
            };
            string tmp = path + ".tmp";
            File.WriteAllText(tmp, JsonSerializer.Serialize(doc, Json));
            File.Move(tmp, path, overwrite: true);
        }

        private static object Stats(ModelStats s) => new { hits = s.Hits, scored = s.Scored, rate = s.HitRate };

        private static readonly JsonSerializerOptions Json = new()
        {
            WriteIndented = true,
            DefaultIgnoreCondition = JsonIgnoreCondition.Never,
        };
    }
}
