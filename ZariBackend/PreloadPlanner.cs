// ============================================================
//  PreloadPlanner.cs
//  Decides WHICH apps to preload this tick. Pure logic, unit-tested.
//
//  Rules (same as the Flutter app):
//    1. An app that is already open is never predicted or preloaded.
//       Its probability is removed and the rest are renormalised, so
//       with Edge open the model's next-best app is chosen instead.
//    2. Blacklisted apps, and apps the device scan says are not
//       installed (InstalledApps), are never predicted or preloaded.
//    3. Pinned apps take the first slots.
//    4. The remaining slots are filled with the model's ranking until
//       the user's "Max pre-loaded applications" count is reached.
//       A candidate below NoiseFloor (10% after renormalising) is
//       treated as "the model rules it out" and skipped.
//    5. When the verifier (the neural network) disagrees with the
//       forest and there are 2+ slots, the verifier's pick takes the
//       last model slot, so the second opinion is covered too.
// ============================================================

using System.Text.Json;
using System.Text.Json.Serialization;

namespace ZariBackend
{
    public enum PickSource { Pinned, Model, Verifier }

    public sealed record PreloadPick(string App, double Probability, PickSource Source);

    public sealed record PreloadPlan(
        IReadOnlyList<PreloadPick> Picks,
        string? TopPrediction,          // best model candidate (not pinned) – scored for hit rate
        double TopProbability,
        string? VerifierTop,            // verifier's best candidate, null if no verifier
        bool Agreed)                    // forest and verifier picked the same top app
    {
        public static readonly PreloadPlan Empty = new(Array.Empty<PreloadPick>(), null, 0, null, false);
    }

    public static class PreloadPlanner
    {
        // 10%: in a replay on 249 unseen snapshots (2026-11-29) picks scored 5-10%
        // were never the app opened (0 of 70); raising 5% -> 10% kept the hit rate
        // and preloaded ~15% fewer apps.
        public const double NoiseFloor = 0.10;

        /// <summary>Probabilities over apps that are not open, renormalised to sum to 1, best first.</summary>
        public static List<(string App, double P)> RankClosedApps(
            IReadOnlyList<string> labels, IReadOnlyList<double> probs,
            ISet<string> openApps, ISet<string> blacklist)
        {
            var keep = new List<(string App, double P)>();
            for (int i = 0; i < labels.Count && i < probs.Count; i++)
            {
                string app = AppName.Normalize(labels[i]);
                if (app.Length == 0 || openApps.Contains(app) || blacklist.Contains(app)) continue;
                keep.Add((app, probs[i]));
            }
            double sum = keep.Sum(k => k.P);
            if (sum <= 0) return new();
            return keep.Select(k => (k.App, k.P / sum)).OrderByDescending(k => k.Item2).ToList();
        }

        public static PreloadPlan Plan(
            IReadOnlyList<string> labels, IReadOnlyList<double> primaryProbs,
            IReadOnlyList<string>? verifierLabels, IReadOnlyList<double>? verifierProbs,
            IEnumerable<string> openApps, PreloadSettings settings,
            IEnumerable<string>? notInstalled = null)
        {
            var open  = new HashSet<string>(openApps.Select(AppName.Normalize), StringComparer.Ordinal);
            // Blacklisted and not-installed apps are excluded the same way.
            var black = new HashSet<string>(settings.BlacklistedApps.Concat(notInstalled ?? Array.Empty<string>())
                                                    .Select(AppName.Normalize), StringComparer.Ordinal);
            int slots = Math.Clamp(settings.MaxPreloadApps, 1, PreloadSettings.MaxSlots);

            var ranked = RankClosedApps(labels, primaryProbs, open, black);
            List<(string App, double P)>? vRanked = verifierLabels != null && verifierProbs != null
                ? RankClosedApps(verifierLabels, verifierProbs, open, black) : null;

            string? top = ranked.Count > 0 ? ranked[0].App : null;
            string? vTop = vRanked is { Count: > 0 } ? vRanked[0].App : null;
            bool agreed = top != null && top == vTop;

            var picks = new List<PreloadPick>();
            var used  = new HashSet<string>(StringComparer.Ordinal);

            foreach (var pin in settings.PinnedApps.Select(AppName.Normalize))
            {
                if (picks.Count >= slots) break;
                if (pin.Length == 0 || open.Contains(pin) || black.Contains(pin) || !used.Add(pin)) continue;
                double p = ranked.FirstOrDefault(r => r.App == pin).P;
                picks.Add(new PreloadPick(pin, p, PickSource.Pinned));
            }

            foreach (var (app, p) in ranked)
            {
                if (picks.Count >= slots) break;
                if (p < NoiseFloor) break;   // ranked is sorted: nothing further qualifies
                if (used.Add(app)) picks.Add(new PreloadPick(app, p, PickSource.Model));
            }

            // Second opinion: make sure the verifier's choice is warmed too.
            if (!agreed && vTop != null && slots >= 2 && !used.Contains(vTop))
            {
                double vp = vRanked![0].P;
                if (vp >= NoiseFloor)
                {
                    int first = picks.FindIndex(x => x.Source == PickSource.Model);
                    int last  = picks.FindLastIndex(x => x.Source == PickSource.Model);
                    var pick = new PreloadPick(vTop, vp, PickSource.Verifier);
                    if (picks.Count < slots) picks.Add(pick);
                    else if (last > first) picks[last] = pick;   // never replace the model's own best pick
                }
            }

            return new PreloadPlan(picks, top, top != null ? ranked[0].P : 0, vTop, agreed);
        }
    }

    /// <summary>
    /// Apps seen open in the last <see cref="Grace"/> still count as open. Right after
    /// you close an app ZARI should not predict it straight back, and a tick that fails
    /// to see a window (empty app list at boot or on a locked screen) should not make
    /// open apps look closed.
    /// </summary>
    public sealed class RecentlyOpen
    {
        public static readonly TimeSpan Grace = TimeSpan.FromMinutes(10);
        private readonly Dictionary<string, DateTime> _seen = new(StringComparer.Ordinal);

        /// <summary>Records the apps open now and returns them plus every app seen open within the grace period.</summary>
        public List<string> Update(IEnumerable<string> openNow, DateTime now)
        {
            foreach (var app in openNow.Select(AppName.Normalize))
                if (app.Length > 0) _seen[app] = now;
            foreach (var stale in _seen.Where(kv => now - kv.Value > Grace).Select(kv => kv.Key).ToList())
                _seen.Remove(stale);
            return _seen.Keys.ToList();
        }
    }

    /// <summary>
    /// When a "ready" toast may show: at most one every 30 minutes, but an app at or
    /// above the high-confidence bar (85% by default) skips that wait.
    /// Per app, 30 minutes must also pass since its last toast or since it was last seen
    /// open (i.e. since you closed it), so a steady 90% guess or a just-closed app is not
    /// announced again straight away.
    /// </summary>
    public static class NotifyPolicy
    {
        public static readonly TimeSpan Gap = TimeSpan.FromMinutes(30);

        /// <summary>True when [app]'s own 30 minutes (since its last toast or last seen open) are up.</summary>
        public static bool Due(string app, DateTime now, IReadOnlyDictionary<string, DateTime> lastPerApp) =>
            !lastPerApp.TryGetValue(app, out var t) || now - t >= Gap;

        public static bool ShouldNotify(IEnumerable<(string App, double P)> freshlyWarmed, double highConfidence,
                                        DateTime now, DateTime? lastToast, IReadOnlyDictionary<string, DateTime> lastPerApp)
        {
            var due = freshlyWarmed.Where(f => Due(f.App, now, lastPerApp)).ToList();
            if (due.Count == 0) return false;
            if (lastToast is null || now - lastToast.Value >= Gap) return true;
            return due.Any(f => f.P >= highConfidence);
        }
    }

    /// <summary>
    /// User settings shared with the Flutter app through
    /// Documents\ZARI_Data\zari_settings.json (Flutter writes it whenever a
    /// setting changes; the engine re-reads it when the file changes).
    /// </summary>
    public sealed class PreloadSettings
    {
        public const int MaxSlots = 5;

        [JsonPropertyName("max_preload_apps")]          public int MaxPreloadApps { get; set; } = 3;
        [JsonPropertyName("app_preload_enabled")]       public bool PreloadEnabled { get; set; } = true;
        [JsonPropertyName("prediction_engine_enabled")] public bool PredictionEnabled { get; set; } = true;
        [JsonPropertyName("min_confidence")]            public double NotifyConfidence { get; set; } = 0.85;
        /// <summary>Start Java IDEs (Android Studio...) minimised in the background when >= 85% likely (on by default).</summary>
        [JsonPropertyName("prelaunch_heavy_apps")]      public bool PrelaunchHeavyApps { get; set; } = true;
        /// <summary>Settings → "Prediction notifications": the engine's "pre-warmed" toasts.</summary>
        [JsonPropertyName("prediction_notifications")]  public bool PredictionNotifications { get; set; } = true;
        [JsonPropertyName("pinned_apps")]               public List<string> PinnedApps { get; set; } = new();
        [JsonPropertyName("blacklisted_apps")]          public List<string> BlacklistedApps { get; set; } = new();

        // ── Safety (Settings → Safety Monitor) ──
        /// <summary>Preloading stops at or above this CPU temperature (°C).</summary>
        [JsonPropertyName("temp_threshold_c")]          public double TempThresholdC { get; set; } = 75.0;   // = ResourceSafetyGuard default
        [JsonPropertyName("battery_threshold_pct")]     public double BatteryThresholdPct { get; set; } = 20.0;
        [JsonPropertyName("ram_threshold_pct")]         public double RamThresholdPct { get; set; } = 80.0;  // = ResourceSafetyGuard default; at or over it predictions stop

        // ── Green Mode (null = not published, use the engine's own setting) ──
        [JsonPropertyName("green_mode")]                public bool? GreenMode { get; set; }

        // ── Prediction schedules from the Flutter Scheduler (null = not published) ──
        [JsonPropertyName("schedules")]                 public List<ScheduleRule>? Schedules { get; set; }

        // ── Context triggers (FR3.1) ──
        [JsonPropertyName("trigger_boot")]              public bool TriggerBoot { get; set; } = true;
        [JsonPropertyName("trigger_unlock")]            public bool TriggerUnlock { get; set; } = true;
        [JsonPropertyName("trigger_audio")]             public bool TriggerAudio { get; set; } = true;

        // ── Gaming mode (FR7.2) ──
        [JsonPropertyName("gaming_snooze_notifications")] public bool GamingSnoozeNotifications { get; set; } = true;
        [JsonPropertyName("gaming_keep_screen_on")]       public bool GamingKeepScreenOn { get; set; } = true;

        public static string DefaultPath => Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "zari_settings.json");

        public static PreloadSettings Parse(string json)
        {
            var s = JsonSerializer.Deserialize<PreloadSettings>(json) ?? new PreloadSettings();
            s.MaxPreloadApps = Math.Clamp(s.MaxPreloadApps, 1, MaxSlots);
            s.PinnedApps ??= new();
            s.BlacklistedApps ??= new();
            return s;
        }
    }

    /// <summary>A blocked time window from the Flutter Scheduler. Day: 1 = Monday … 7 = Sunday.</summary>
    public sealed class ScheduleRule
    {
        [JsonPropertyName("day")]          public int Day { get; set; }
        [JsonPropertyName("start_minute")] public int StartMinute { get; set; }
        [JsonPropertyName("end_minute")]   public int EndMinute { get; set; }
        [JsonPropertyName("enabled")]      public bool Enabled { get; set; } = true;

        /// <summary>True when <paramref name="t"/> falls inside this enabled window (end exclusive).</summary>
        public bool Blocks(DateTime t)
        {
            int day = t.DayOfWeek == DayOfWeek.Sunday ? 7 : (int)t.DayOfWeek;
            int m = t.Hour * 60 + t.Minute;
            if (!Enabled) return false;
            if (StartMinute <= EndMinute) return day == Day && m >= StartMinute && m < EndMinute;
            // Overnight (22:00-07:00): from the start on its day to the end on the next day.
            return (day == Day && m >= StartMinute) || (day == Day % 7 + 1 && m < EndMinute);
        }
    }

    /// <summary>Reads <see cref="PreloadSettings"/> from disk, re-reading only when the file changes.</summary>
    public sealed class PreloadSettingsSource
    {
        private readonly string _path;
        private DateTime _stamp;
        private PreloadSettings _current = new();

        public PreloadSettingsSource(string? path = null) => _path = path ?? PreloadSettings.DefaultPath;

        public PreloadSettings Current
        {
            get
            {
                try
                {
                    if (!File.Exists(_path)) return _current;
                    var stamp = File.GetLastWriteTimeUtc(_path);
                    if (stamp != _stamp)
                    {
                        _current = PreloadSettings.Parse(File.ReadAllText(_path));
                        _stamp = stamp;
                        Console.WriteLine($"[Settings] Loaded: preload {_current.MaxPreloadApps} app(s), " +
                                          $"enabled={_current.PreloadEnabled}, pinned={_current.PinnedApps.Count}, " +
                                          $"blacklisted={_current.BlacklistedApps.Count}");
                    }
                }
                catch (Exception ex)
                {
                    // A half-written or broken file keeps the last good settings.
                    Console.WriteLine($"[Settings] Could not read {_path}: {ex.Message}");
                }
                return _current;
            }
        }
    }
}
