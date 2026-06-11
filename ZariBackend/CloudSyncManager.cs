// ============================================================
//  CloudSyncManager.cs  –  Module 9
//  Syncs model files and user preferences with a remote API
//  (Firebase REST or custom endpoint).
//  Falls back gracefully when the network is unavailable.
// ============================================================

using System.Net.Http.Json;
using System.Text.Json;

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
            "https://your-firebase-project.firebaseio.com";

        private readonly ZariContext  _db;
        private readonly HttpClient   _http;
        private readonly LocalDataManager _local;
        private string _baseUrl;

        public CloudSyncManager(ZariContext db, LocalDataManager local)
        {
            _db    = db;
            _local = local;
            _http  = new HttpClient { Timeout = TimeSpan.FromSeconds(30) };
            _baseUrl = DefaultBaseUrl;
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>Upload the active local model file to cloud storage.</summary>
        public async Task<SyncStatus> UploadModel()
        {
            string? path = await _local.GetActiveModelPath();

            if (path is null || !File.Exists(path))
            {
                return Fail("UploadModel", "Model file not found locally.");
            }

            try
            {
                await _LoadBaseUrl();
                byte[] bytes   = await File.ReadAllBytesAsync(path);
                string b64     = Convert.ToBase64String(bytes);
                string fileName = Path.GetFileName(path);

                // POST to Firebase Storage REST API (or your own endpoint)
                var payload = new { fileName, data = b64, uploadedAt = DateTime.UtcNow };
                var resp    = await _http.PostAsJsonAsync(
                    $"{_baseUrl}/models.json", payload);

                resp.EnsureSuccessStatusCode();
                Console.WriteLine($"[CloudSync] ☁️  Model uploaded: {fileName}");
                return Ok("UploadModel", $"Uploaded {fileName} ({bytes.Length / 1024} KB)");
            }
            catch (Exception ex)
            {
                return Fail("UploadModel", ex.Message);
            }
        }

        /// <summary>Download the latest model from cloud and save locally.</summary>
        public async Task<SyncStatus> DownloadModel()
        {
            try
            {
                await _LoadBaseUrl();
                var resp = await _http.GetAsync($"{_baseUrl}/models.json");
                resp.EnsureSuccessStatusCode();

                var json = await resp.Content.ReadAsStringAsync();
                using var doc = JsonDocument.Parse(json);

                // Expect: { "fileName": "...", "data": "<base64>" }
                var root     = doc.RootElement;
                string fileName = root.GetProperty("fileName").GetString() ?? "zari_rf.tflite";
                string b64      = root.GetProperty("data").GetString() ?? string.Empty;
                byte[] bytes    = Convert.FromBase64String(b64);

                string savePath = Path.Combine(
                    AppContext.BaseDirectory, "models", fileName);
                await File.WriteAllBytesAsync(savePath, bytes);
                await _local.ManageModelStorage(fileName);

                Console.WriteLine($"[CloudSync] ⬇️  Model downloaded: {fileName}");
                return Ok("DownloadModel", $"Saved {fileName} ({bytes.Length / 1024} KB)");
            }
            catch (Exception ex)
            {
                return Fail("DownloadModel", ex.Message);
            }
        }

        /// <summary>Push unsynced app_settings rows to the cloud.</summary>
        public async Task<SyncStatus> SyncUserData()
        {
            try
            {
                await _LoadBaseUrl();
                var settings = _db.AppSettings.ToList();

                var payload = settings.ToDictionary(s => s.Key, s => (object)s.Value);
                var resp    = await _http.PutAsJsonAsync(
                    $"{_baseUrl}/settings.json", payload);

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
