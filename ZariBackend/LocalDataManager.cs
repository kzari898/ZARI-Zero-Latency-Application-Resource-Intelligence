// ============================================================
//  LocalDataManager.cs  –  Module 8
//  Handles all local SQLite persistence for ZARI:
//    – Context logs
//    – Inference history
//    – Model storage metadata
// ============================================================

using Microsoft.EntityFrameworkCore;

namespace ZariBackend
{
    public class LocalDataManager
    {
        private readonly ZariContext _db;
        private const string ModelsDir = "models";

        public LocalDataManager(ZariContext db)
        {
            _db = db;
            EnsureModelDirectory();
        }

        // ── Context data ─────────────────────────────────────────

        /// <summary>Persist a user activity context snapshot.</summary>
        public async Task SaveContextData(UserActivityContext ctx)
        {
            var log = new ContextLog
            {
                Timestamp    = ctx.Timestamp,
                TriggerType  = "scheduled",
                WifiSsid     = ctx.WifiSsid,
                ActiveApp    = ctx.ActiveApplication,
                SystemState  = ctx.SystemState,
                RunningApps  = string.Join(",", ctx.RunningApps),
            };
            _db.ContextLogs.Add(log);
            await _db.SaveChangesAsync();
        }

        /// <summary>Retrieve the most recent context logs (newest first).</summary>
        public async Task<List<ContextLog>> RetrieveLogs(int limit = 200)
        {
            return await _db.ContextLogs
                .AsNoTracking()
                .OrderByDescending(l => l.Timestamp)
                .Take(limit)
                .ToListAsync();
        }

        /// <summary>Save a prediction result to inference_history.</summary>
        /// <returns>The new row's Id.</returns>
        public async Task<string> SaveInferenceResult(PredictionResult result, int outcome = Outcome.Pending, string? id = null)
        {
            id ??= Guid.NewGuid().ToString();
            _db.InferenceHistory.Add(new InferenceRecord
            {
                Id           = id,
                PredictedApp = result.PredictedApp,
                Confidence   = result.ConfidenceScore,
                WasCorrect   = outcome,
                PredictedAt  = result.PredictedAt,
            });
            await _db.SaveChangesAsync();
            return id;
        }

        public const string HitScoringSinceKey = "hit_scoring_since";

        /// <summary>
        /// When launch scoring (LaunchScorer) started on this PC; set on first call.
        /// Rows before it were scored by the old 10-minute rule and are not counted.
        /// Stored like EF's DateTime text so the Flutter app can compare it to PredictedAt.
        /// </summary>
        public async Task<DateTime> HitScoringSince()
        {
            var s = await _db.AppSettings.AsNoTracking().FirstOrDefaultAsync(x => x.Key == HitScoringSinceKey);
            if (s != null && DateTime.TryParse(s.Value, System.Globalization.CultureInfo.InvariantCulture,
                                               System.Globalization.DateTimeStyles.None, out var since))
                return since;
            var now = DateTime.Now;
            await UpsertSetting(HitScoringSinceKey, now.ToString("yyyy-MM-dd HH:mm:ss", System.Globalization.CultureInfo.InvariantCulture));
            return now;
        }

        /// <summary>Live hit rate over the last <paramref name="days"/> days of launch scoring (hits / (hits + misses)).</summary>
        public async Task<(int Hits, int Misses, double? Rate)> GetHitRate(int days = 7)
        {
            var since = DateTime.Now.AddDays(-days);
            var start = await HitScoringSince();
            if (start > since) since = start;
            var q = _db.InferenceHistory.AsNoTracking().Where(r => r.PredictedAt >= since);
            int hits   = await q.CountAsync(r => r.WasCorrect == Outcome.Hit);
            int misses = await q.CountAsync(r => r.WasCorrect == Outcome.Miss);
            return (hits, misses, hits + misses > 0 ? (double)hits / (hits + misses) : null);
        }

        // ── Model storage ────────────────────────────────────────

        /// <summary>
        /// Register a model file path in the app_settings table.
        /// The actual file should be placed at the given path.
        /// </summary>
        public async Task ManageModelStorage(string modelFileName)
        {
            string fullPath = Path.Combine(
                AppContext.BaseDirectory, ModelsDir, modelFileName);

            await UpsertSetting("active_model_path", fullPath);
            await UpsertSetting("model_registered_at", DateTime.Now.ToString("O"));

            bool exists = File.Exists(fullPath);
            Console.WriteLine(exists
                ? $"[LocalData] ✅ Model registered: {fullPath}"
                : $"[LocalData] ⚠️  Model file not found at {fullPath} – path saved for future use.");
        }

        /// <summary>Persists full model versioning metadata into app_settings.</summary>
        public async Task SaveModelMetadata(string version, double accuracy, int datasetRows, string? modelHash = null)
        {
            await UpsertSetting("model_version", version);
            await UpsertSetting("model_accuracy", accuracy.ToString("F4"));
            await UpsertSetting("model_dataset_rows", datasetRows.ToString());
            await UpsertSetting("model_trained_at", DateTime.UtcNow.ToString("o"));
            if (!string.IsNullOrEmpty(modelHash))
            {
                await UpsertSetting("model_hash", modelHash);
            }
            Console.WriteLine($"[LocalData] 🔖 Saved model metadata: v{version}, Acc={accuracy:P1}, Rows={datasetRows}");
        }

        /// <summary>Retrieves current model metadata from app_settings.</summary>
        public async Task<(string version, double accuracy, int datasetRows, DateTime? trainedAt)> GetModelMetadata()
        {
            var verSetting = await _db.AppSettings.AsNoTracking().FirstOrDefaultAsync(s => s.Key == "model_version");
            var accSetting = await _db.AppSettings.AsNoTracking().FirstOrDefaultAsync(s => s.Key == "model_accuracy");
            var rowSetting = await _db.AppSettings.AsNoTracking().FirstOrDefaultAsync(s => s.Key == "model_dataset_rows");
            var dateSetting = await _db.AppSettings.AsNoTracking().FirstOrDefaultAsync(s => s.Key == "model_trained_at");

            string version = verSetting?.Value ?? "1.0.0";
            double accuracy = double.TryParse(accSetting?.Value, out var acc) ? acc : 0.945;
            int datasetRows = int.TryParse(rowSetting?.Value, out var rows) ? rows : 5000;
            DateTime? trainedAt = DateTime.TryParse(dateSetting?.Value, out var dt) ? dt : null;

            return (version, accuracy, datasetRows, trainedAt);
        }

        /// <summary>Return the currently active model path from settings.</summary>
        public async Task<string?> GetActiveModelPath()
        {
            var setting = await _db.AppSettings
                .AsNoTracking()
                .FirstOrDefaultAsync(s => s.Key == "active_model_path");
            return setting?.Value;
        }

        /// <summary>
        /// Daily clean-up (spec FR8.1 business rule: drop outdated rows, keep the recent
        /// rolling data). Removes predictions that were never scored and are older than
        /// 2 days, all predictions and context logs older than <paramref name="keepDays"/>,
        /// and old AppSnapshots. Scored hits/misses inside the window are kept for the
        /// hit rate. Training data (ContextSnapshots) is never touched.
        /// </summary>
        public async Task<int> Maintain(int keepDays = 30)
        {
            var oldCut = DateTime.Now.AddDays(-keepDays);
            var unscoredCut = DateTime.Now.AddDays(-2);
            int n = 0;
            n += await _db.InferenceHistory
                .Where(r => r.PredictedAt < oldCut ||
                            (r.PredictedAt < unscoredCut && (r.WasCorrect == Outcome.Pending || r.WasCorrect == Outcome.NotScored)))
                .ExecuteDeleteAsync();
            n += await _db.ContextLogs.Where(l => l.Timestamp < oldCut).ExecuteDeleteAsync();
            n += await _db.AppSnapshots.Where(a => a.Timestamp < oldCut).ExecuteDeleteAsync();
            return n;
        }

        /// <summary>Delete context logs older than <paramref name="days"/> days.</summary>
        public async Task<int> PurgeOldLogs(int days = 30)
        {
            var cutoff = DateTime.Now.AddDays(-days);
            var old    = _db.ContextLogs.Where(l => l.Timestamp < cutoff);
            int count  = old.Count();
            _db.ContextLogs.RemoveRange(old);
            await _db.SaveChangesAsync();
            Console.WriteLine($"[LocalData] 🗑️  Purged {count} logs older than {days} days.");
            return count;
        }

        // ── Private helpers ──────────────────────────────────────

        private void EnsureModelDirectory()
        {
            string dir = Path.Combine(AppContext.BaseDirectory, ModelsDir);
            Directory.CreateDirectory(dir);
        }

        private async Task UpsertSetting(string key, string value)
        {
            var existing = await _db.AppSettings
                .FirstOrDefaultAsync(s => s.Key == key);
            if (existing is null)
                _db.AppSettings.Add(new AppSetting { Key = key, Value = value });
            else
            {
                existing.Value = value;
                _db.AppSettings.Update(existing);
            }
            await _db.SaveChangesAsync();
        }
    }
}
