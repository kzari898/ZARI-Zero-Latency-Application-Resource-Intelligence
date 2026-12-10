// ============================================================
//  PredictionEngine.cs  –  Module 4
//  Predicts the app the user is about to open.
//
//  Models (all optional, each verified on load):
//    1. zari_forest.json  – RandomForest from auto_retrain_service.py,
//                           parity-checked against sklearn. Primary model.
//    2. zari_mlp.json     – the deep neural network (same network as the
//                           Flutter TFLite model), parity-checked against
//                           Keras. Checks the forest and is its backup.
//    3. zari_weights.json – legacy class-centroid model, only if neither
//                           of the above loads.
//    4. frequency heuristic over running apps, if no model file exists.
//
//  Apps that are already open are never predicted: their probability is
//  removed and the rest renormalised (PreloadPlanner.RankClosedApps).
//
//  Model files are watched: after a retrain writes a new file, the next
//  prediction reloads it. A broken new file is rejected and the previous
//  model keeps running.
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

    public enum ModelKind { None, Forest, Network, Centroid, Frequency }

    /// <summary>One model's probabilities over its labels.</summary>
    public sealed record ModelScores(ModelKind Model, IReadOnlyList<string> Labels, double[] Probs);

    public class PredictionResult
    {
        public string   PredictedApp    { get; set; } = string.Empty;
        public double   ConfidenceScore { get; set; }
        /// <summary>True when the planner chose at least one app to preload this tick.</summary>
        public bool     ShouldPreload   { get; set; }
        public DateTime PredictedAt     { get; set; }
        public ModelKind Model          { get; set; }
        /// <summary>Top-3 (app, probability) among apps that are not open, best first.</summary>
        public IReadOnlyList<(string App, double P)> Top { get; set; } = Array.Empty<(string, double)>();
        /// <summary>The neural network's best app, when it ran (null otherwise).</summary>
        public string?  VerifierApp     { get; set; }
        public bool     Verified        { get; set; }

        public override string ToString() =>
            $"{PredictedApp} ({ConfidenceScore:P1}, {Model})" +
            (VerifierApp == null ? "" : Verified ? " – confirmed by network" : $" – network says {VerifierApp}");
    }

    public class PredictionEngine
    {
        private const string ForestPath  = "models/zari_forest.json";
        private const string MlpPath     = "models/zari_mlp.json";
        private const string WeightsPath = "models/zari_weights.json";

        private readonly string _baseDir;
        private ForestModel?      _forest;
        private MlpModel?         _mlp;
        private ZariModelWeights? _weights;
        private DateTime _forestStamp, _mlpStamp, _weightsStamp;
        private double _lastConfidence;
        private string _lastPrediction = string.Empty;

        private readonly Dictionary<string, int> _appFrequency = new(StringComparer.OrdinalIgnoreCase);

        public PredictionEngine(string? baseDir = null) => _baseDir = baseDir ?? AppContext.BaseDirectory;

        public ModelKind ActiveModel =>
            _forest != null ? ModelKind.Forest : _mlp != null ? ModelKind.Network
            : _weights != null ? ModelKind.Centroid : ModelKind.Frequency;

        public ForestModel? Forest => _forest;
        public MlpModel? Network => _mlp;

        // ── Load ─────────────────────────────────────────────────

        public void LoadModel()
        {
            LoadForest(force: true);
            LoadMlp(force: true);
            if (_forest == null && _mlp == null) LoadCentroids(force: true);
            Console.WriteLine($"[PredictionEngine] Primary: {ActiveModel}" +
                              (_forest != null && _mlp != null ? " | verifier: Network" : ""));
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
            LoadMlp(force: false);
            if (_forest == null && _mlp == null) LoadCentroids(force: false);
        }

        private void LoadForest(bool force)
        {
            if (!Changed(ForestPath, ref _forestStamp, force, out var path)) return;
            try
            {
                _forest = ForestModel.Load(path);   // validates + parity check
                Console.WriteLine($"[PredictionEngine] Forest loaded: {_forest.TreeCount} trees, " +
                                  $"{_forest.Labels.Count} apps, trained {_forest.TrainedAt}");
            }
            catch (Exception ex) { Console.WriteLine($"[PredictionEngine] Rejected {ForestPath}: {ex.Message}"); }
        }

        private void LoadMlp(bool force)
        {
            if (!Changed(MlpPath, ref _mlpStamp, force, out var path)) return;
            try
            {
                _mlp = MlpModel.Load(path);
                Console.WriteLine($"[PredictionEngine] Neural network loaded: {_mlp.LayerCount} dense layers, " +
                                  $"{_mlp.Labels.Count} apps, trained {_mlp.TrainedAt}");
            }
            catch (Exception ex) { Console.WriteLine($"[PredictionEngine] Rejected {MlpPath}: {ex.Message}"); }
        }

        private void LoadCentroids(bool force)
        {
            if (!Changed(WeightsPath, ref _weightsStamp, force, out var path))
            {
                if (force && !File.Exists(path)) Console.WriteLine("[PredictionEngine] No model files found; using frequency heuristic.");
                return;
            }
            try
            {
                var w = JsonSerializer.Deserialize<ZariModelWeights>(File.ReadAllText(path),
                    new JsonSerializerOptions { PropertyNameCaseInsensitive = true });
                if (w == null || w.Labels.Count == 0 || w.Centroids.Count != w.Labels.Count)
                    throw new InvalidDataException("Empty or inconsistent centroid file.");
                _weights = w;
                Console.WriteLine($"[PredictionEngine] Legacy centroid model loaded: {w.Labels.Count} classes.");
            }
            catch (Exception ex) { Console.WriteLine($"[PredictionEngine] Rejected {WeightsPath}: {ex.Message}"); }
        }

        private bool Changed(string rel, ref DateTime stamp, bool force, out string path)
        {
            path = Path.Combine(_baseDir, rel);
            if (!File.Exists(path)) return false;
            var s = File.GetLastWriteTimeUtc(path);
            if (!force && s == stamp) return false;
            stamp = s;
            return true;
        }

        // ── Scoring ──────────────────────────────────────────────

        /// <summary>Raw probabilities from the forest, or null when it is not loaded.</summary>
        public ModelScores? ScoreForest(RawContext raw, SwitchHistory? history = null) =>
            _forest == null ? null : new ModelScores(ModelKind.Forest, _forest.Labels, _forest.PredictProba(
                _forest.PrevAppLabels is { } prev
                    ? FeatureVector.BuildWithHistory(raw, prev, history?.Prev1 ?? SwitchHistory.None, history?.Prev2 ?? SwitchHistory.None)
                    : FeatureVector.Build(raw)));

        /// <summary>Raw probabilities from the neural network, or null when it is not loaded.</summary>
        public ModelScores? ScoreNetwork(RawContext raw) =>
            _mlp == null ? null : new ModelScores(ModelKind.Network, _mlp.Labels, _mlp.PredictProba(FeatureVector.Build(raw)));

        /// <summary>Legacy centroid or frequency scores, used only when neither real model loaded.</summary>
        public ModelScores ScoreFallback(UserActivityContext context, RawContext raw)
        {
            foreach (var app in context.RunningApps)
                _appFrequency[app] = _appFrequency.GetValueOrDefault(app, 0) + 1;

            if (_weights != null)
            {
                var x = FeatureVector.Build(raw);
                var scores = _weights.Centroids.Select(c => CosineSimilarity(x, c)).ToArray();
                return new ModelScores(ModelKind.Centroid, _weights.Labels, Softmax(scores, temperature: 0.5));
            }
            int total = Math.Max(1, _appFrequency.Values.Sum());
            var labels = _appFrequency.Keys.ToList();
            return new ModelScores(ModelKind.Frequency, labels,
                labels.Select(l => (double)_appFrequency[l] / total).ToArray());
        }

        public static RawContext DefaultRaw(UserActivityContext context) => new()
        {
            Timestamp          = context.Timestamp != default ? context.Timestamp : DateTime.Now,
            WifiConnected      = !string.IsNullOrEmpty(context.WifiSsid),
            ForegroundAppCount = context.RunningApps.Count,
        };

        // ── Inference ────────────────────────────────────────────

        /// <summary>
        /// Best app the user does not already have open, from the forest (or the
        /// best available model), checked against the neural network.
        /// </summary>
        public PredictionResult? PredictNextApp(UserActivityContext context, RawContext? raw = null)
        {
            raw ??= DefaultRaw(context);
            var primary  = ScoreForest(raw) ?? ScoreNetwork(raw) ?? ScoreFallback(context, raw);
            var verifier = primary.Model == ModelKind.Forest ? ScoreNetwork(raw) : null;
            var plan = PreloadPlanner.Plan(primary.Labels, primary.Probs, verifier?.Labels, verifier?.Probs,
                                           context.RunningApps, new PreloadSettings { MaxPreloadApps = 1 });
            return ToResult(primary, plan);
        }

        /// <summary>Builds the result for a plan made by the caller (the main loop uses this).</summary>
        public PredictionResult? ToResult(ModelScores primary, PreloadPlan plan)
        {
            if (plan.TopPrediction == null) return null;
            // The plan's own ranking: same exclusions (open, not installed, blacklisted) as the picks.
            var top = (plan.Top ?? Array.Empty<(string App, double P)>()).ToList();
            _lastPrediction = plan.TopPrediction;
            _lastConfidence = plan.TopProbability;
            Console.WriteLine($"[PredictionEngine] {primary.Model}: {string.Join(", ", top.Select(t => $"{t.App}={t.P:P0}"))}" +
                              (plan.VerifierTop == null ? "" : plan.Agreed ? " | network agrees" : $" | network: {plan.VerifierTop}"));
            return new PredictionResult
            {
                PredictedApp    = plan.TopPrediction,
                ConfidenceScore = plan.TopProbability,
                ShouldPreload   = plan.Picks.Count > 0,
                PredictedAt     = DateTime.Now,
                Model           = primary.Model,
                Top             = top,
                VerifierApp     = plan.VerifierTop,
                Verified        = plan.Agreed,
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
