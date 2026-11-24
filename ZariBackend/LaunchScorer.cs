// ============================================================
//  LaunchScorer.cs
//  Scores live predictions so the dashboard can show a real hit rate.
//
//  InferenceHistory rows (since the "hit_scoring_since" setting):
//  one per app the user launched; PredictedApp = that app,
//  WasCorrect 1 = HIT (ZARI had it predicted / preloaded), 0 = MISS.
//  Older rows (-1 pending, 2 not scored, 10-minute-window 0/1) stay as
//  history but are not counted. Hit rate = hits / (hits + misses).
// ============================================================

namespace ZariBackend
{
    public static class Outcome
    {
        public const int Pending = -1, Miss = 0, Hit = 1, NotScored = 2;
    }

    /// <summary>
    /// Scores ZARI when the user launches an app: was it among the apps ZARI had
    /// predicted / preloaded on the tick before? Switching to an app that is already
    /// open is not scored (preloading cannot help it), and neither is sitting in one
    /// app (the old 10-minute rule counted every quiet 10 minutes as a miss).
    /// Pure logic: no I/O, unit-tested.
    /// </summary>
    public sealed class LaunchScorer
    {
        private HashSet<string>? _open;                                   // null until the first tick
        private HashSet<string> _picks = new(StringComparer.Ordinal);

        /// <summary>Apps open now that were not open on the previous call (none on the first call).</summary>
        public IReadOnlyList<string> NewlyOpened(IEnumerable<string> openNow)
        {
            var now = new HashSet<string>(openNow.Select(AppName.Normalize).Where(a => a.Length > 0), StringComparer.Ordinal);
            var fresh = _open == null ? new List<string>() : now.Where(a => !_open.Contains(a)).ToList();
            _open = now;
            return fresh;
        }

        /// <summary>The apps ZARI has ready this tick (the preload plan's picks).</summary>
        public void SetPicks(IEnumerable<string> apps) =>
            _picks = new HashSet<string>(apps.Select(AppName.Normalize), StringComparer.Ordinal);

        public bool WasReady(string app) => _picks.Contains(AppName.Normalize(app));

        /// <summary>Forget state while predictions are paused, so nothing opened meanwhile is scored.</summary>
        public void Reset() { _open = null; _picks.Clear(); }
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
