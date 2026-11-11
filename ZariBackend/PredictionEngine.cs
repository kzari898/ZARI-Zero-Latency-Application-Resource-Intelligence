// ============================================================
//  PredictionEngine.cs  –  Module 4
//  Predicts the app the user is about to use.
//
//  Model order (first that loads wins):
//    1. zari_forest.json  – the RandomForest from auto_retrain_service.py,
//                           run by ForestModel and verified against sklearn
//                           on load. Its held-out accuracy is the one reported.
//    2. zari_weights.json – legacy class-centroid model (cosine similarity).
//    3. frequency heuristic over running apps.
//
//  The model files are watched: after a retrain writes a new file, the next
//  prediction reloads it (no restart needed). A broken new file is rejected
//  and the previous model keeps running.
// ============================================================

using System.Text.Json;

namespace ZariBackend
{
    internal sealed class ZariModelWeights
    {
        public List<string>         Labels    { get; set; } = [];
        public List<List<double>>   Centroids { get; set; } = [];  // [n_classes × 12]
        public double               Accuracy  { get; set; }
        public string               TrainedAt { get; set; } = "";
    }

    public enum ModelKind { None, Forest, Centroid, Frequency }

    public class PredictionResult
    {
        public const double PreloadThreshold = 0.85;

        public string   PredictedApp    { get; set; } = string.Empty;
        public double   ConfidenceScore { get; set; }
        public bool     ShouldPreload   => ConfidenceScore >= PreloadThreshold;
        public DateTime PredictedAt     { get; set; }
        public ModelKind Model          { get; set; }
        /// <summary>Top-3 (app, probability), best first.</summary>
        public IReadOnlyList<(string App, double P)> Top { get; set; } = Array.Empty<(string, double)>();

        public override string ToString() =>
            $"{PredictedApp} ({ConfidenceScore:P1}, {Model}) – {(ShouldPreload ? "PRELOAD" : "watch")}";
    }

    public class PredictionEngine
    {
        private const string ForestPath  = "models/zari_forest.json";
        private const string WeightsPath = "models/zari_weights.json";

        private readonly string _baseDir;
        private ForestModel?      _forest;
        private ZariModelWeights? _weights;
        private DateTime _forestStamp, _weightsStamp;
        private double _lastConfidence;
        private string _lastPrediction = string.Empty;

        private readonly Dictionary<string, int> _appFrequency = new(StringComparer.OrdinalIgnoreCase);

        public PredictionEngine(string? baseDir = null) => _baseDir = baseDir ?? AppContext.BaseDirectory;

        public ModelKind ActiveModel =>
            _forest != null ? ModelKind.Forest : _weights != null ? ModelKind.Centroid : ModelKind.Frequency;

        public ForestModel? Forest => _forest;

        // ── Load ─────────────────────────────────────────────────

        public void LoadModel()
        {
            LoadForest(force: true);
            if (_forest == null) LoadCentroids(force: true);
            Console.WriteLine($"[PredictionEngine] Active model: {ActiveModel}");
        }

        public void HotReloadModel()
        {
            Console.WriteLine("[PredictionEngine] Hot-reloading model...");
            LoadModel();
        }

        /// <summary>Reloads a model file that changed on disk since it was last loaded.</summary>
        public void ReloadIfChanged()
        {
            LoadForest(force: false);
            if (_forest == null) LoadCentroids(force: false);
        }

        private void LoadForest(bool force)
        {
            string path = Path.Combine(_baseDir, ForestPath);
            if (!File.Exists(path)) return;
            var stamp = File.GetLastWriteTimeUtc(path);
            if (!force && stamp == _forestStamp) return;
            _forestStamp = stamp;
            try
            {
                _forest = ForestModel.Load(path);   // validates + parity check
                Console.WriteLine($"[PredictionEngine] Forest loaded: {_forest.TreeCount} trees, " +
                                  $"{_forest.Labels.Count} apps, trained {_forest.TrainedAt}");
            }
            catch (Exception ex)
            {
                // Keep whatever model was running before.
                Console.WriteLine($"[PredictionEngine] Rejected {ForestPath}: {ex.Message}");
            }
        }

        private void LoadCentroids(bool force)
        {
            string path = Path.Combine(_baseDir, WeightsPath);
            if (!File.Exists(path))
            {
                if (force) Console.WriteLine("[PredictionEngine] No model files found; using frequency heuristic.");
                return;
            }
            var stamp = File.GetLastWriteTimeUtc(path);
            if (!force && stamp == _weightsStamp) return;
            _weightsStamp = stamp;
            try
            {
                var w = JsonSerializer.Deserialize<ZariModelWeights>(File.ReadAllText(path),
                    new JsonSerializerOptions { PropertyNameCaseInsensitive = true });
                if (w == null || w.Labels.Count == 0 || w.Centroids.Count != w.Labels.Count)
                    throw new InvalidDataException("Empty or inconsistent centroid file.");
                _weights = w;
                Console.WriteLine($"[PredictionEngine] Legacy centroid model loaded: {w.Labels.Count} classes.");
            }
            catch (Exception ex)
            {
                Console.WriteLine($"[PredictionEngine] Rejected {WeightsPath}: {ex.Message}");
            }
        }

        // ── Inference ────────────────────────────────────────────

        /// <param name="raw">
        /// Live readings from <see cref="BackgroundDataCollector.CaptureRawContextAsync"/>.
        /// When null, only time and app count are real and the rest use training defaults.
        /// </param>
        public PredictionResult? PredictNextApp(UserActivityContext context, RawContext? raw = null)
        {
            if (context.RunningApps.Count == 0) return null;

            foreach (var app in context.RunningApps)
                _appFrequency[app] = _appFrequency.GetValueOrDefault(app, 0) + 1;

            raw ??= new RawContext
            {
                Timestamp          = context.Timestamp != default ? context.Timestamp : DateTime.Now,
                WifiConnected      = !string.IsNullOrEmpty(context.WifiSsid),
                ForegroundAppCount = context.RunningApps.Count,
            };

            double[] probs;
            IReadOnlyList<string> labels;
            ModelKind kind;

            if (_forest != null)
            {
                probs  = _forest.PredictProba(FeatureVector.Build(raw));
                labels = _forest.Labels;
                kind   = ModelKind.Forest;
            }
            else if (_weights != null)
            {
                var x = FeatureVector.Build(raw);
                var scores = _weights.Centroids.Select(c => CosineSimilarity(x, c)).ToArray();
                probs  = Softmax(scores, temperature: 0.5);
                labels = _weights.Labels;
                kind   = ModelKind.Centroid;
            }
            else
            {
                int total = _appFrequency.Values.Sum();
                labels = _appFrequency.Keys.ToList();
                probs  = labels.Select(l => (double)_appFrequency[l] / total).ToArray();
                kind   = ModelKind.Frequency;
            }

            var top = probs.Select((p, i) => (App: labels[i], P: p))
                           .OrderByDescending(t => t.P).Take(3).ToList();

            _lastPrediction = top[0].App;
            _lastConfidence = top[0].P;
            Console.WriteLine($"[PredictionEngine] {kind}: {string.Join(", ", top.Select(t => $"{t.App}={t.P:P0}"))}");

            return new PredictionResult
            {
                PredictedApp    = top[0].App,
                ConfidenceScore = top[0].P,
                PredictedAt     = DateTime.Now,
                Model           = kind,
                Top             = top,
            };
        }

        public double GetPredictionConfidence() => _lastConfidence;
        public string GetLastPrediction() => _lastPrediction;

        // ── Math (legacy centroid path) ───────────────────────────

        private static double CosineSimilarity(float[] a, IList<double> b)
        {
            int n = Math.Min(12, Math.Min(a.Length, b.Count));   // centroids use the first 12 features
            double dot = 0, magA = 0, magB = 0;
            for (int i = 0; i < n; i++)
            {
                dot += a[i] * b[i]; magA += a[i] * a[i]; magB += b[i] * b[i];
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
    }
}
