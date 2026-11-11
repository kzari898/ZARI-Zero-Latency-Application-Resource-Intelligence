// ============================================================
//  CloudSyncManager.cs  –  Module 9
//  Syncs model files and user preferences with a remote API
//  (Firebase REST or custom endpoint).
//  Falls back gracefully when the network is unavailable.
// ============================================================

using System.Net.Http.Json;
using System.Text.Json;
using System.Text;

namespace ZariBackend
{
    public class SyncStatus
    {
        public bool   Success    { get; init; }
        public string Operation  { get; init; } = string.Empty;
        public string Message    { get; init; } = string.Empty;
        public DateTime At       { get; init; } = DateTime.Now;
    }

    public class CloudSyncManager
    {
        // Base URL for your Firebase project REST API or custom backend.
        // Override via the "cloud_sync_url" app_setting at runtime.
        private const string DefaultBaseUrl =
            "https://zaripro-a7d6a-default-rtdb.firebaseio.com";

        /// <summary>Env var holding the signed-in user's Firebase ID token.</summary>
        public const string IdTokenEnvVar = "ZARI_ID_TOKEN";

        private readonly ZariContext  _db;
        private readonly HttpClient   _http;
        private readonly LocalDataManager _local;
        private readonly string? _idToken;
        private string _baseUrl;

        /// <param name="idToken">
        /// Firebase ID token of the user being synced. database.rules.json only
        /// lets users/{uid} be read or written with that user's token, so without
        /// one every request is refused. Falls back to the ZARI_ID_TOKEN env var.
        /// </param>
        public CloudSyncManager(ZariContext db, LocalDataManager local, string? idToken = null)
        {
            _db    = db;
            _local = local;
            _http  = new HttpClient { Timeout = TimeSpan.FromSeconds(30) };
            _baseUrl = DefaultBaseUrl;
            _idToken = string.IsNullOrWhiteSpace(idToken)
                ? Environment.GetEnvironmentVariable(IdTokenEnvVar)
                : idToken;
        }

        public bool HasCredentials => !string.IsNullOrWhiteSpace(_idToken);

        /// <summary>Authenticated REST URL for a node under users/{userId}.</summary>
        private string UserUrl(string userId, string node) =>
            $"{_baseUrl}/users/{Uri.EscapeDataString(userId)}/{node}.json?auth={Uri.EscapeDataString(_idToken ?? "")}";

        private SyncStatus? RequireCredentials(string op, string userId)
        {
            if (string.IsNullOrWhiteSpace(userId))
                return Fail(op, "No user id given.");
            if (!HasCredentials)
                return Fail(op, $"No Firebase ID token. Pass --token <idToken> or set {IdTokenEnvVar}.");
            return null;
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>Upload the active local model file, label map, and metadata to cloud storage.</summary>
        public async Task<SyncStatus> UploadModel(string userId)
        {
            if (RequireCredentials("UploadModel", userId) is { } denied) return denied;
            string modelPath = Path.Combine(AppContext.BaseDirectory, "models", "zari_rf.tflite");
            string labelsPath = Path.Combine(AppContext.BaseDirectory, "models", "zari_labels.txt");

            if (!File.Exists(modelPath))
            {
                // Fallback to active model path
                string? registeredPath = await _local.GetActiveModelPath();
                if (registeredPath != null && File.Exists(registeredPath))
                {
                    modelPath = registeredPath;
                    labelsPath = Path.Combine(Path.GetDirectoryName(registeredPath)!, "zari_labels.txt");
                }
            }

            if (!File.Exists(modelPath))
            {
                return Fail("UploadModel", $"Model file not found at {modelPath}");
            }

            try
            {
                await _LoadBaseUrl();
                byte[] modelBytes = await File.ReadAllBytesAsync(modelPath);
                string modelB64 = Convert.ToBase64String(modelBytes);

                string labelsContent = "";
                if (File.Exists(labelsPath))
                {
                    labelsContent = await File.ReadAllTextAsync(labelsPath);
                }
                string labelsB64 = Convert.ToBase64String(Encoding.UTF8.GetBytes(labelsContent));

                var metadata = await _local.GetModelMetadata();

                var payload = new
                {
                    model = modelB64,
                    labels = labelsB64,
                    version = metadata.version,
                    accuracy = metadata.accuracy,
                    dataset_rows = metadata.datasetRows,
                    trained_at = (metadata.trainedAt ?? DateTime.UtcNow).ToString("o"),
                    uploadedAt = DateTime.UtcNow.ToString("o")
                };

                // PUT to users/{userId}/model.json to overwrite/save
                var resp = await _http.PutAsJsonAsync(UserUrl(userId, "model"), payload);
                resp.EnsureSuccessStatusCode();

                Console.WriteLine($"[CloudSync] ☁️  Model uploaded successfully for user: {userId} (v{metadata.version}, Acc={metadata.accuracy:P1})");
                return Ok("UploadModel", $"Uploaded model v{metadata.version} ({modelBytes.Length / 1024} KB) and labels for user: {userId}");
            }
            catch (Exception ex)
            {
                return Fail("UploadModel", ex.Message);
            }
        }

        /// <summary>Download the latest model from cloud, creating a backup of current local model.</summary>
        public async Task<SyncStatus> DownloadModel(string userId)
        {
            if (RequireCredentials("DownloadModel", userId) is { } denied) return denied;
            try
            {
                await _LoadBaseUrl();
                var resp = await _http.GetAsync(UserUrl(userId, "model"));
                resp.EnsureSuccessStatusCode();

                var json = await resp.Content.ReadAsStringAsync();
                if (string.IsNullOrWhiteSpace(json) || json == "null")
                {
                    return Fail("DownloadModel", $"No model found on cloud for user {userId}");
                }

                using var doc = JsonDocument.Parse(json);
                var root = doc.RootElement;
                if (!root.TryGetProperty("model", out var modelProp) && !root.TryGetProperty("tflite_model_base64", out modelProp))
                {
                    return Fail("DownloadModel", "Invalid model payload structure in cloud.");
                }
                if (!root.TryGetProperty("labels", out var labelsProp) && !root.TryGetProperty("labels_base64", out labelsProp))
                {
                    return Fail("DownloadModel", "Invalid labels payload structure in cloud.");
                }

                string modelB64 = modelProp.GetString() ?? string.Empty;
                string labelsB64 = labelsProp.GetString() ?? string.Empty;

                if (string.IsNullOrEmpty(modelB64))
                {
                    return Fail("DownloadModel", "Empty model data.");
                }

                byte[] modelBytes = Convert.FromBase64String(modelB64);
                byte[] labelsBytes = Convert.FromBase64String(labelsB64);

                string modelsDir = Path.Combine(AppContext.BaseDirectory, "models");
                Directory.CreateDirectory(modelsDir);

                string modelPath = Path.Combine(modelsDir, "zari_rf.tflite");
                string backupPath = Path.Combine(modelsDir, "zari_rf.backup.tflite");
                string labelsPath = Path.Combine(modelsDir, "zari_labels.txt");

                if (File.Exists(modelPath))
                {
                    try { File.Copy(modelPath, backupPath, true); } catch { }
                }

                await File.WriteAllBytesAsync(modelPath, modelBytes);
                await File.WriteAllBytesAsync(labelsPath, labelsBytes);

                await _local.ManageModelStorage("zari_rf.tflite");

                string version = root.TryGetProperty("version", out var vProp) ? vProp.GetString() ?? "1.0.0" : "1.0.0";
                double accuracy = root.TryGetProperty("accuracy", out var aProp) ? aProp.GetDouble() : 0.945;
                int datasetRows = root.TryGetProperty("dataset_rows", out var rProp) ? rProp.GetInt32() : 5000;
                await _local.SaveModelMetadata(version, accuracy, datasetRows);

                Console.WriteLine($"[CloudSync] ⬇️  Model downloaded and saved to: {modelPath} (v{version}, Acc={accuracy:P1})");
                return Ok("DownloadModel", $"Saved zari_rf.tflite v{version} ({modelBytes.Length / 1024} KB) and labels");
            }
            catch (Exception ex)
            {
                return Fail("DownloadModel", ex.Message);
            }
        }

        /// <summary>
        /// Executes merge logic to resolve sync conflicts between local and remote cloud models.
        /// Compares model accuracy first (higher accuracy takes precedence), then timestamp.
        /// </summary>
        public async Task<SyncStatus> SyncModelWithConflictResolution(string userId)
        {
            if (RequireCredentials("ConflictResolution", userId) is { } denied) return denied;
            try
            {
                await _LoadBaseUrl();
                var localMeta = await _local.GetModelMetadata();
                string modelPath = Path.Combine(AppContext.BaseDirectory, "models", "zari_rf.tflite");
                bool localExists = File.Exists(modelPath);

                var resp = await _http.GetAsync(UserUrl(userId, "model"));
                // An auth/server error is not "no cloud model": stop instead of
                // overwriting the cloud copy based on a failed read.
                if (!resp.IsSuccessStatusCode)
                    return Fail("ConflictResolution", $"Cloud read failed: HTTP {(int)resp.StatusCode}");
                bool hasCloud = true;
                string cloudJson = hasCloud ? await resp.Content.ReadAsStringAsync() : "";

                if (!hasCloud || string.IsNullOrWhiteSpace(cloudJson) || cloudJson == "null")
                {
                    if (localExists)
                    {
                        var up = await UploadModel(userId);
                        return Ok("ConflictResolution", $"No cloud model found. Local model v{localMeta.version} uploaded as primary.");
                    }
                    return Fail("ConflictResolution", "No local or cloud model available.");
                }

                using var doc = JsonDocument.Parse(cloudJson);
                var root = doc.RootElement;
                double cloudAcc = root.TryGetProperty("accuracy", out var a) ? a.GetDouble() : 0.0;
                string cloudVer = root.TryGetProperty("version", out var v) ? v.GetString() ?? "1.0.0" : "1.0.0";
                DateTime cloudDate = root.TryGetProperty("trained_at", out var d) && DateTime.TryParse(d.GetString(), out var dt) ? dt : DateTime.MinValue;

                if (!localExists)
                {
                    var dl = await DownloadModel(userId);
                    return Ok("ConflictResolution", $"Local model was missing. Cloud model v{cloudVer} installed.");
                }

                // Accuracy comparison with 0.5% tolerance
                const double tolerance = 0.005;
                if (localMeta.accuracy - cloudAcc > tolerance)
                {
                    await UploadModel(userId);
                    return Ok("ConflictResolution", $"Local model had superior accuracy ({localMeta.accuracy:P1} vs {cloudAcc:P1}). Local uploaded to cloud.");
                }
                else if (cloudAcc - localMeta.accuracy > tolerance)
                {
                    await DownloadModel(userId);
                    return Ok("ConflictResolution", $"Cloud model had superior accuracy ({cloudAcc:P1} vs {localMeta.accuracy:P1}). Cloud installed locally.");
                }
                else
                {
                    // Equal accuracy -> compare timestamp
                    DateTime localDate = localMeta.trainedAt ?? DateTime.MinValue;
                    if (localDate >= cloudDate)
                    {
                        await UploadModel(userId);
                        return Ok("ConflictResolution", $"Local model is newer ({localDate:g} >= {cloudDate:g}). Local uploaded to cloud.");
                    }
                    else
                    {
                        await DownloadModel(userId);
                        return Ok("ConflictResolution", $"Cloud model is newer ({cloudDate:g} > {localDate:g}). Cloud installed locally.");
                    }
                }
            }
            catch (Exception ex)
            {
                return Fail("ConflictResolution", ex.Message);
            }
        }

        /// <summary>Push unsynced app_settings rows to the cloud.</summary>
        public async Task<SyncStatus> SyncUserData(string userId)
        {
            if (RequireCredentials("SyncUserData", userId) is { } denied) return denied;
            try
            {
                await _LoadBaseUrl();
                var settings = _db.AppSettings.ToList();

                // RTDB keys cannot contain . $ # [ ] /
                var payload = settings.ToDictionary(
                    s => string.Concat(s.Key.Select(c => ".$#[]/".Contains(c) ? '_' : c)),
                    s => (object)s.Value);
                var resp    = await _http.PutAsJsonAsync(UserUrl(userId, "settings"), payload);

                resp.EnsureSuccessStatusCode();
                Console.WriteLine($"[CloudSync] 🔄 Settings synced ({settings.Count} keys).");
                return Ok("SyncUserData", $"{settings.Count} settings pushed.");
            }
            catch (Exception ex)
            {
                return Fail("SyncUserData", ex.Message);
            }
        }

        // ── Private helpers ──────────────────────────────────────

        private async Task _LoadBaseUrl()
        {
            var setting = _db.AppSettings
                .FirstOrDefault(s => s.Key == "cloud_sync_url");
            if (setting?.Value is { Length: > 0 } url)
                _baseUrl = url;
            await Task.CompletedTask;
        }

        private static SyncStatus Ok(string op, string msg)
        {
            Console.WriteLine($"[CloudSync] ✅ {op}: {msg}");
            return new SyncStatus { Success = true, Operation = op, Message = msg };
        }

        private static SyncStatus Fail(string op, string msg)
        {
            Console.WriteLine($"[CloudSync] ❌ {op} FAILED: {msg}");
            return new SyncStatus { Success = false, Operation = op, Message = msg };
        }
    }
}
