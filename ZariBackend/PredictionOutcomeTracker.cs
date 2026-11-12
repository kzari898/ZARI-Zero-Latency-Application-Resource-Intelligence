// ============================================================
//  PredictionOutcomeTracker.cs
//  Scores live predictions so the dashboard can show a real hit rate.
//
//  InferenceHistory.WasCorrect:
//    -1  pending / unknown (also rows from before tracking existed)
//     1  HIT      – predicted app came to the foreground within the window
//     0  MISS     – it did not
//     2  NOT SCORED – the app was already in the foreground when predicted
//                    (no anticipation), or an open prediction for the same
//                    app already exists (the loop repeats every ~10 s).
//  Hit rate = hits / (hits + misses). Pure logic: no I/O, unit-tested.
// ============================================================

namespace ZariBackend
{
    public static class Outcome
    {
        public const int Pending = -1, Miss = 0, Hit = 1, NotScored = 2;
    }

    public sealed class PredictionOutcomeTracker
    {
        public static readonly TimeSpan DefaultWindow = TimeSpan.FromMinutes(10);

        private readonly TimeSpan _window;
        private readonly List<(string Id, string App, DateTime At)> _open = new();

        public PredictionOutcomeTracker(TimeSpan? window = null) => _window = window ?? DefaultWindow;

        public int OpenCount => _open.Count;

        /// <summary>
        /// Re-opens a prediction saved before an engine restart, so it is still
        /// scored (otherwise every restart left its open predictions pending forever).
        /// </summary>
        public void Restore(string id, string predictedApp, DateTime at)
        {
            string app = AppName.Normalize(predictedApp);
            if (app.Length == 0 || _open.Any(o => o.Id == id)) return;
            _open.Add((id, app, at));
        }

        /// <summary>
        /// Registers a new prediction. Returns the outcome to store right away
        /// (<see cref="Outcome.NotScored"/>) or <see cref="Outcome.Pending"/> if it is now being tracked.
        /// </summary>
        public int OnPrediction(string id, string predictedApp, string activeApp, DateTime at)
        {
            string app = AppName.Normalize(predictedApp);
            if (app.Length == 0 || app == AppName.Normalize(activeApp)) return Outcome.NotScored;
            if (_open.Any(o => o.App == app)) return Outcome.NotScored;
            _open.Add((id, app, at));
            return Outcome.Pending;
        }

        /// <summary>
        /// Call every tick with the current foreground app. Returns the
        /// predictions that were resolved by this observation.
        /// </summary>
        public List<(string Id, int Outcome)> Observe(string activeApp, DateTime now)
        {
            string active = AppName.Normalize(activeApp);
            var resolved = new List<(string, int)>();
            for (int i = _open.Count - 1; i >= 0; i--)
            {
                var o = _open[i];
                if (active.Length > 0 && o.App == active && now - o.At <= _window)
                    resolved.Add((o.Id, Outcome.Hit));
                else if (now - o.At > _window)
                    resolved.Add((o.Id, Outcome.Miss));
                else
                    continue;
                _open.RemoveAt(i);
            }
            return resolved;
        }
    }

    /// <summary>
    /// Canonical app names, matching extract_primary_app() + ALIASES in
    /// scripts/auto_retrain_service.py, so model labels and live window
    /// names compare equal ("Code.exe", "VS Code", "code" -> "vs code").
    /// </summary>
    public static class AppName
    {
        private static readonly Dictionary<string, string> Aliases = new(StringComparer.Ordinal)
        {
            ["studio64"] = "android studio", ["studio"] = "android studio", ["androidstudio"] = "android studio",
            ["android_studio"] = "android studio", ["msedge"] = "edge", ["code"] = "vs code",
            ["obs64"] = "obs studio", ["obs32"] = "obs studio", ["obs"] = "obs studio",
            ["winword"] = "word", ["powerpnt"] = "powerpoint",
            ["sublime_text"] = "sublime text", ["sublime"] = "sublime text",
            ["pycharm64"] = "pycharm", ["clion64"] = "clion", ["webstorm64"] = "webstorm",
            ["unity"] = "unity editor", ["unrealeditor"] = "unreal editor",
            ["epicgameslauncher"] = "epic games", ["explorer"] = "file explorer",
            ["taskmgr"] = "task manager", ["idea64"] = "intellij idea", ["rider64"] = "rider",
            ["datagrip64"] = "datagrip", ["devenv"] = "visual studio",
            ["cmd"] = "command prompt", ["windowsterminal"] = "windows terminal", ["riotclient"] = "riot client",
        };

        public static string Normalize(string? name)
        {
            if (string.IsNullOrWhiteSpace(name)) return string.Empty;
            string s = name.Trim().ToLowerInvariant();
            if (s.EndsWith(".exe")) s = s[..^4];
            return Aliases.TryGetValue(s, out var a) ? a : s;
        }
    }
}
