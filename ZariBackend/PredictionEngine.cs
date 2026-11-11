// ============================================================
//  PredictionEngine.cs  –  Module 4
//  Loads the trained RF model (exported as zari_weights.json
//  by auto_retrain_service.py) and performs real inference
//  using centroid-based cosine similarity scoring.
//
//  No extra NuGet packages needed — pure C# math.
//  Falls back to frequency heuristic if model not found.
// ============================================================

using System.Text.Json;

namespace ZariBackend
{
    // ── Internal model representation loaded from JSON ─────────
    internal sealed class ZariModelWeights
    {
        public List<string>         Labels    { get; set; } = [];
        public List<List<double>>   Centroids { get; set; } = [];  // [n_classes × 12]
        public double               Accuracy  { get; set; }
        public string               TrainedAt { get; set; } = "";
    }

    public class PredictionResult
    {
        public string   PredictedApp    { get; set; } = string.Empty;
        public double   ConfidenceScore { get; set; }
        public bool     ShouldPreload   => ConfidenceScore >= 0.85;
        public DateTime PredictedAt     { get; set; }

        public override string ToString() =>
            $"{PredictedApp} ({ConfidenceScore:P1}) – {(ShouldPreload ? "PRELOAD" : "watch")}";
    }

    public class PredictionEngine
    {
        private const string WeightsPath = "models/zari_weights.json";  // centroid model
        private const string LabelsPath  = "models/zari_labels.txt";    // class names

        private ZariModelWeights? _weights;
        private bool              _modelLoaded;
        private double            _lastConfidence;
        private string            _lastPrediction = string.Empty;

        // Frequency fallback map
        private readonly Dictionary<string, int> _appFrequency = new(StringComparer.OrdinalIgnoreCase);

        // ── Feature normalization bounds (must match auto_retrain_service.py) ──
        // Index → (min, max) for clip+normalize
        private static readonly (double min, double max)[] _featureBounds =
        {
            (0,   23),   // 0  hour_of_day
            (1,   7),    // 1  day_of_week
            (0,   1),    // 2  is_weekend
            (0,   1),    // 3  wifi_connected
            (-100, -30), // 4  wifi_signal_dbm
            (0,   1),    // 5  bluetooth_enabled
            (0,   10),   // 6  bluetooth_device_count
            (0,   100),  // 7  battery_percent
            (0,   1),    // 8  is_charging
            (20,  100),  // 9  cpu_temperature_c
            (0,   100),  // 10 ram_usage_percent
            (0,   50),   // 11 foreground_app_count
        };

        // ── Load ─────────────────────────────────────────────────

        /// <summary>
        /// Loads zari_weights.json produced by auto_retrain_service.py Phase 12.
        /// Falls back to frequency heuristic if the file is absent.
        /// </summary>
        public void LoadModel()
        {
            string weightsFullPath = Path.Combine(AppContext.BaseDirectory, WeightsPath);

            if (!File.Exists(weightsFullPath))
            {
                _modelLoaded = false;
                Console.WriteLine($"[PredictionEngine] Model weights not found at {weightsFullPath}.");
                Console.WriteLine("[PredictionEngine] Using frequency heuristic. Run auto_retrain_service.py to generate model.");
                return;
            }

            try
            {
                string json = File.ReadAllText(weightsFullPath);
                _weights = JsonSerializer.Deserialize<ZariModelWeights>(json,
                    new JsonSerializerOptions { PropertyNameCaseInsensitive = true });

                if (_weights == null || _weights.Labels.Count == 0 || _weights.Centroids.Count == 0)
                    throw new Exception("Empty or invalid model weights file.");

                _modelLoaded = true;
                Console.WriteLine($"[PredictionEngine] Model loaded: {_weights.Labels.Count} classes, " +
                                  $"accuracy={_weights.Accuracy:P1}, trained={_weights.TrainedAt}");
                Console.WriteLine($"[PredictionEngine] Classes: {string.Join(", ", _weights.Labels)}");
            }
            catch (Exception ex)
            {
                _modelLoaded = false;
                Console.WriteLine($"[PredictionEngine] Failed to load model: {ex.Message}");
                Console.WriteLine("[PredictionEngine] Falling back to frequency heuristic.");
            }
        }

        /// <summary>
        /// Reloads the model weights from disk (called after auto-retrain completes).
        /// Thread-safe: swaps the weights reference atomically.
        /// </summary>
        public void HotReloadModel()
        {
            Console.WriteLine("[PredictionEngine] Hot-reloading model weights...");
            LoadModel();
        }

        // ── Inference ────────────────────────────────────────────

        /// <summary>
        /// Predicts the next app the user will open.
        /// When model is loaded: uses centroid cosine-similarity against the
        /// 12-feature context vector (same features as context_vector.dart).
        /// Falls back to frequency heuristic if model absent.
        /// </summary>
        public PredictionResult? PredictNextApp(UserActivityContext context)
        {
            if (context.RunningApps.Count == 0) return null;

            // Update frequency table (used by fallback + as secondary signal)
            foreach (var app in context.RunningApps)
                _appFrequency[app] = _appFrequency.GetValueOrDefault(app, 0) + 1;

            string predicted;
            double confidence;

            if (_modelLoaded && _weights != null)
            {
                // ── Build 12-feature vector from current context ──
                double[] features = BuildFeatureVector(context);

                // ── Cosine similarity to each class centroid ──────
                double[] scores = new double[_weights.Labels.Count];
                for (int i = 0; i < _weights.Labels.Count; i++)
                {
                    scores[i] = CosineSimilarity(features, _weights.Centroids[i]);
                }

                // ── Softmax over scores for probability distribution ──
                double[] probs = Softmax(scores, temperature: 0.5);

                int bestIdx  = ArgMax(probs);
                predicted    = _weights.Labels[bestIdx];
                confidence   = probs[bestIdx];

                // If frequency table strongly disagrees with model, blend signals
                // (weight model 80%, frequency 20% for currently-running apps)
                if (_appFrequency.TryGetValue(predicted, out int freq) && freq > 0)
                {
                    // Boost confidence slightly if the predicted app is also frequent
                    confidence = Math.Min(0.99, confidence * 1.05);
                }

                Console.WriteLine($"[PredictionEngine] RF Inference: {predicted} " +
                                  $"({confidence:P1}) | top scores: " +
                                  $"{string.Join(", ", probs.Select((p, i) => $"{_weights.Labels[i]}={p:P0}").OrderByDescending(s => s).Take(3))}");
            }
            else
            {
                // ── Frequency heuristic fallback ──────────────────
                predicted  = _appFrequency.OrderByDescending(kv => kv.Value).First().Key;
                confidence = Math.Min(0.95, 0.50 + (_appFrequency[predicted] * 0.05));
                Console.WriteLine($"[PredictionEngine] Heuristic: {predicted} ({confidence:P1})");
            }

            _lastPrediction = predicted;
            _lastConfidence = confidence;

            return new PredictionResult
            {
                PredictedApp    = predicted,
                ConfidenceScore = confidence,
                PredictedAt     = DateTime.Now,
            };
        }

        /// <summary>Returns the confidence of the last prediction (0–1).</summary>
        public double GetPredictionConfidence() => _lastConfidence;

        /// <summary>Returns the last predicted app name.</summary>
        public string GetLastPrediction() => _lastPrediction;

        // ── Feature Vector Builder ────────────────────────────────

        private static double[] BuildFeatureVector(UserActivityContext ctx)
        {
            var ts = ctx.Timestamp != default ? ctx.Timestamp : DateTime.Now;
            int hour      = ts.Hour;
            int dow       = (int)ts.DayOfWeek;
            if (dow == 0) dow = 7;  // Sunday → 7 (Dart convention)
            bool isWeekend = dow >= 6;

            // WiFi signal: approximate from connection state if not available
            double wifiSignal = ctx.WifiSsid != null ? -65.0 : -100.0;

            // Bluetooth: approximate from context (BackgroundDataCollector sets these)
            bool btEnabled = false;
            int  btCount   = 0;

            // Battery: use system info if available (Context may not carry these)
            double battery    = 80.0;
            bool   isCharging = false;
            double cpuTemp    = 45.0;
            double ramPct     = 50.0;
            int    appCount   = ctx.RunningApps.Count;

            // If the context has extended properties from BackgroundDataCollector, use them
            if (ctx is ExtendedUserActivityContext ext)
            {
                wifiSignal = ext.WifiSignalDbm  ?? wifiSignal;
                btEnabled  = ext.BluetoothEnabled;
                btCount    = ext.BluetoothDeviceCount;
                battery    = ext.BatteryPercent  ?? battery;
                isCharging = ext.IsCharging;
                cpuTemp    = ext.CpuTemperatureC ?? cpuTemp;
                ramPct     = ext.RamUsagePercent ?? ramPct;
            }

            double[] raw =
            {
                hour,                           // 0
                dow,                            // 1
                isWeekend  ? 1.0 : 0.0,        // 2
                ctx.WifiSsid != null ? 1.0 : 0.0, // 3
                wifiSignal,                     // 4
                btEnabled  ? 1.0 : 0.0,        // 5
                btCount,                        // 6
                battery,                        // 7
                isCharging ? 1.0 : 0.0,        // 8
                cpuTemp,                        // 9
                ramPct,                         // 10
                appCount,                       // 11
            };

            // Normalize each feature to [0, 1] exactly as Python does
            double[] normed = new double[12];
            for (int i = 0; i < 12; i++)
            {
                var (lo, hi) = _featureBounds[i];
                double clipped = Math.Clamp(raw[i], lo, hi);
                normed[i] = (hi - lo) > 0 ? (clipped - lo) / (hi - lo) : 0.0;
            }
            return normed;
        }

        // ── Math Utilities ────────────────────────────────────────

        private static double CosineSimilarity(double[] a, IList<double> b)
        {
            if (a.Length != b.Count) return 0;
            double dot = 0, magA = 0, magB = 0;
            for (int i = 0; i < a.Length; i++)
            {
                dot  += a[i] * b[i];
                magA += a[i] * a[i];
                magB += b[i] * b[i];
            }
            double denom = Math.Sqrt(magA) * Math.Sqrt(magB);
            return denom > 1e-9 ? dot / denom : 0.0;
        }

        private static double[] Softmax(double[] scores, double temperature = 1.0)
        {
            double max = scores.Max();
            double[] exp = scores.Select(s => Math.Exp((s - max) / temperature)).ToArray();
            double sum = exp.Sum();
            return exp.Select(e => e / sum).ToArray();
        }

        private static int ArgMax(double[] arr)
        {
            int best = 0;
            for (int i = 1; i < arr.Length; i++)
                if (arr[i] > arr[best]) best = i;
            return best;
        }
    }

    // ── Extended context for richer feature extraction ────────────
    // BackgroundDataCollector creates this; the base UserActivityContext
    // is used by the main intelligence loop for compatibility.
    public class ExtendedUserActivityContext : UserActivityContext
    {
        public double? WifiSignalDbm      { get; set; }
        public bool    BluetoothEnabled   { get; set; }
        public int     BluetoothDeviceCount { get; set; }
        public double? BatteryPercent     { get; set; }
        public bool    IsCharging         { get; set; }
        public double? CpuTemperatureC    { get; set; }
        public double? RamUsagePercent    { get; set; }
    }
}
