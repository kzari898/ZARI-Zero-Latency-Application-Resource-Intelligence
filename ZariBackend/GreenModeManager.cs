// ============================================================
//  GreenModeManager.cs  –  Module 1
//  Manages the Green Mode toggle for ZARI.
//  State is persisted in the app_settings table (SQLite).
//  When enabled, prediction frequency is reduced.
// ============================================================

using Microsoft.EntityFrameworkCore;

namespace ZariBackend
{
    public class GreenModeManager
    {
        private const string SettingKey = "green_mode";
        private readonly ZariContext _db;

        // In-memory cache to avoid hitting SQLite every call
        private bool _cachedState;
        private bool _loaded;

        public GreenModeManager(ZariContext db)
        {
            _db = db;
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>Enables Green Mode and persists state.</summary>
        public async Task EnableGreenMode()
        {
            await SetState(true);
            Console.WriteLine("[GreenMode] ✅ GREEN MODE ENABLED – reduced polling active.");
        }

        /// <summary>Disables Green Mode and persists state.</summary>
        public async Task DisableGreenMode()
        {
            await SetState(false);
            Console.WriteLine("[GreenMode] ⚡ Green Mode DISABLED – full speed restored.");
        }

        /// <summary>Returns true if Green Mode is currently active.</summary>
        public async Task<bool> IsGreenModeActive()
        {
            if (ExternalState is bool fromApp) return fromApp;
            if (!_loaded) await Load();
            return _cachedState;
        }

        /// <summary>
        /// Returns the polling interval based on current mode.
        /// Green Mode ON  → GreenIntervalSeconds (15 s default, set in the app)
        /// Green Mode OFF → 3 seconds (standard)
        /// </summary>
        public async Task<TimeSpan> GetPollInterval()
        {
            // Spec FR10.2: predictions every 3 s in Normal Mode, every 15 s (user can pick up to 5 min) in Green Mode.
            return await IsGreenModeActive()
                ? TimeSpan.FromSeconds(GreenIntervalSeconds)
                : TimeSpan.FromSeconds(3);
        }

        /// <summary>
        /// Green Mode as set in the Flutter app (zari_settings.json). When set, it
        /// wins over the engine's own stored value, so one toggle drives both.
        /// </summary>
        public bool? ExternalState { get; set; }

        public const int DefaultGreenSeconds = 15;
        public int GreenIntervalSeconds { get; set; } = DefaultGreenSeconds;

        // ── Private helpers ──────────────────────────────────────

        private async Task Load()
        {
            using var db = new ZariContext();
            var setting = await db.AppSettings
                .AsNoTracking()
                .FirstOrDefaultAsync(s => s.Key == SettingKey);

            _cachedState = setting?.Value == "1";
            _loaded = true;
        }

        private async Task SetState(bool on)
        {
            _cachedState = on;
            _loaded = true;

            using var db = new ZariContext();
            var existing = await db.AppSettings
                .FirstOrDefaultAsync(s => s.Key == SettingKey);

            if (existing is null)
            {
                db.AppSettings.Add(new AppSetting { Key = SettingKey, Value = on ? "1" : "0" });
            }
            else
            {
                existing.Value = on ? "1" : "0";
                db.AppSettings.Update(existing);
            }

            await db.SaveChangesAsync();
        }
    }
}
