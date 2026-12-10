// ============================================================
//  SwitchHistory.cs
//  Live twin of _switches() in scripts/auto_retrain_service.py:
//  the app the user is in (the one the next switch leaves) and the
//  one before it, counting only apps the forest knows. A gap of
//  more than 10 minutes starts a new session (no history).
// ============================================================

namespace ZariBackend
{
    public sealed class SwitchHistory
    {
        public static readonly TimeSpan SessionGap = TimeSpan.FromMinutes(10);   // = SWITCH_GAP
        public const string None = "none";

        private string? _last, _before;
        private DateTime? _lastSeen;

        /// <summary>The app the next switch leaves (prev_app in training).</summary>
        public string Prev1 => _last ?? None;
        /// <summary>The app before it (prev_app_2 in training).</summary>
        public string Prev2 => _before ?? None;

        /// <summary>One engine tick. <paramref name="activeApp"/> is normalised (AppName.Normalize);
        /// <paramref name="known"/> says whether the forest knows that app.</summary>
        public void Observe(string? activeApp, DateTime now, Func<string, bool> known)
        {
            if (_lastSeen is DateTime seen && now - seen > SessionGap) _last = _before = null;
            _lastSeen = now;
            if (string.IsNullOrEmpty(activeApp) || !known(activeApp) || activeApp == _last) return;
            _before = _last;
            _last = activeApp;
        }
    }
}
