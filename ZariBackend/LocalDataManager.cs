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
        public async Task SaveInferenceResult(PredictionResult result, bool? wasCorrect = null)
        {
            _db.InferenceHistory.Add(new InferenceRecord
            {
                Id           = Guid.NewGuid().ToString(),
                PredictedApp = result.PredictedApp,
                Confidence   = result.ConfidenceScore,
                WasCorrect   = wasCorrect.HasValue ? (wasCorrect.Value ? 1 : 0) : -1,
                PredictedAt  = result.PredictedAt,
            });
            await _db.SaveChangesAsync();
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
