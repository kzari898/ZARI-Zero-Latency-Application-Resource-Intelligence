// ============================================================
//  PredictionEngine.cs  –  Module 4
//  Loads a TFLite (or stub) model and predicts the next app
//  the user is likely to open, given a context snapshot.
// ============================================================

namespace ZariBackend
{
    public class PredictionResult
    {
        public string PredictedApp    { get; set; } = string.Empty;
        public double ConfidenceScore { get; set; }
        public bool   ShouldPreload   => ConfidenceScore >= 0.85;
        public DateTime PredictedAt  { get; set; }

        public override string ToString() =>
            $"{PredictedApp} ({ConfidenceScore:P1}) – {(ShouldPreload ? "PRELOAD" : "watch")}";
    }

    public class PredictionEngine
    {
        // Path is relative to the backend binary output dir.
        // Drop your real .tflite here; the engine falls back to a
        // frequency-based heuristic if the file is missing.
        private const string ModelPath = "models/zari_rf.tflite";

        private bool        _modelLoaded;
        private double      _lastConfidence;
        private string      _lastPrediction = string.Empty;
        private readonly Random _rng = new();

        // Frequency map: appName → how many times seen recently
        private readonly Dictionary<string, int> _appFrequency = new(StringComparer.OrdinalIgnoreCase);

        // ── Public API ───────────────────────────────────────────

        /// <summary>Attempt to load the TFLite model from disk.</summary>
        public void LoadModel()
        {
            string fullPath = Path.Combine(AppContext.BaseDirectory, ModelPath);

            if (File.Exists(fullPath))
            {
                // Real TFLite loading would call into the TFLite C API or
                // a NuGet binding here.  For now we mark it loaded.
                _modelLoaded = true;
                Console.WriteLine($"[PredictionEngine] ✅ Model loaded from {fullPath}");
            }
            else
            {
                _modelLoaded = false;
                Console.WriteLine($"[PredictionEngine] ⚠️  Model not found at {fullPath}. Using heuristic predictor.");
            }
        }

        /// <summary>
        /// Predict the next app the user will open, given the current context.
        /// Returns null if insufficient data is available.
        /// </summary>
        public PredictionResult? PredictNextApp(UserActivityContext context)
        {
            if (context.RunningApps.Count == 0) return null;

            // Update frequency table
            foreach (var app in context.RunningApps)
            {
                _appFrequency[app] = _appFrequency.GetValueOrDefault(app, 0) + 1;
            }

            string predicted;
            double confidence;

            if (_modelLoaded)
            {
                // ── Stub: replace with real TFLite inference ─────
                // In a real implementation you would:
                //   1. Build a Float32 feature vector from context
                //   2. Call interpreter.Run(input, output)
                //   3. Apply softmax to get probabilities
                predicted  = _appFrequency.OrderByDescending(kv => kv.Value).First().Key;
                confidence = 0.80 + _rng.NextDouble() * 0.18; // 80–98 %
            }
            else
            {
                // Frequency-based heuristic fallback
                predicted  = _appFrequency.OrderByDescending(kv => kv.Value).First().Key;
                confidence = Math.Min(0.95, 0.50 + (_appFrequency[predicted] * 0.05));
            }

            _lastPrediction = predicted;
            _lastConfidence  = confidence;

            var result = new PredictionResult
            {
                PredictedApp    = predicted,
                ConfidenceScore = confidence,
                PredictedAt     = DateTime.Now,
            };

            Console.WriteLine($"[PredictionEngine] 🤖 {result}");
            return result;
        }

        /// <summary>Returns the confidence of the last prediction (0–1).</summary>
        public double GetPredictionConfidence() => _lastConfidence;

        /// <summary>Returns the last predicted app name.</summary>
        public string GetLastPrediction() => _lastPrediction;
    }
}
