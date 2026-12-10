// ============================================================
//  ForestModel.cs
//  Runs the RandomForest exported by auto_retrain_service.py
//  (zari_forest.json, format "zari-forest-v1") in plain C#.
//
//  This is the same model whose held-out accuracy is reported in
//  training_status.json, so the number shown is the model that runs.
//  On load, the embedded parity rows (sklearn predict_proba outputs)
//  are re-predicted; a file that does not reproduce them is rejected.
// ============================================================

using System.Text.Json;
using System.Text.Json.Serialization;

namespace ZariBackend
{
    public sealed class ForestModel
    {
        public const string Format = "zari-forest-v1";
        public const double ParityTolerance = 1e-4;

        public IReadOnlyList<string> Labels { get; }
        public int FeatureCount { get; }
        /// <summary>Switch-trained forest: one-hot order of the last-2-apps inputs (null = context only).</summary>
        public IReadOnlyList<string>? PrevAppLabels { get; }
        public string TrainedAt { get; }
        public JsonElement? Metrics { get; }
        public int TreeCount => _trees.Length;

        private readonly Tree[] _trees;

        private ForestModel(ForestFile file)
        {
            Labels       = file.Labels;
            FeatureCount = file.NFeatures;
            PrevAppLabels = file.PrevAppLabels;
            TrainedAt    = file.TrainedAt ?? "";
            Metrics      = file.Metrics;
            _trees       = file.Trees.Select(t => new Tree(t, file.Labels.Count, file.NFeatures)).ToArray();
        }

        /// <summary>Loads and validates a forest file. Throws <see cref="InvalidDataException"/> if invalid.</summary>
        public static ForestModel Load(string path) => Parse(File.ReadAllText(path));

        public static ForestModel Parse(string json)
        {
            var file = JsonSerializer.Deserialize<ForestFile>(json)
                       ?? throw new InvalidDataException("Empty forest file.");
            if (file.Format != Format)
                throw new InvalidDataException($"Unsupported forest format '{file.Format}', expected '{Format}'.");
            if (file.Labels.Count == 0 || file.Trees.Count == 0 || file.NFeatures <= 0)
                throw new InvalidDataException("Forest has no labels, trees or features.");
            int expected = FeatureVector.Length + 2 * (file.PrevAppLabels?.Count ?? 0);
            if (file.NFeatures != expected)
                throw new InvalidDataException($"Forest expects {file.NFeatures} inputs; this engine builds {expected}.");

            var model = new ForestModel(file);
            model.VerifyParity(file.Parity);
            return model;
        }

        /// <summary>
        /// Class probabilities, averaged over trees exactly like sklearn's
        /// RandomForestClassifier.predict_proba. Inputs are cast to float32
        /// first, because sklearn compares float32(x) to the split threshold.
        /// </summary>
        public double[] PredictProba(IReadOnlyList<float> x)
        {
            if (x.Count != FeatureCount)
                throw new ArgumentException($"Expected {FeatureCount} features, got {x.Count}.");
            var sum = new double[Labels.Count];
            foreach (var tree in _trees) tree.AddLeafProbs(x, sum);
            for (int i = 0; i < sum.Length; i++) sum[i] /= _trees.Length;
            return sum;
        }

        private void VerifyParity(List<ParityRow>? rows)
        {
            if (rows == null || rows.Count == 0)
                throw new InvalidDataException("Forest file has no parity rows; refusing to run an unverified model.");
            foreach (var row in rows)
            {
                var got = PredictProba(row.X);
                for (int i = 0; i < got.Length; i++)
                {
                    if (Math.Abs(got[i] - row.Proba[i]) > ParityTolerance)
                        throw new InvalidDataException(
                            $"Parity check failed: class '{Labels[i]}' got {got[i]:F6}, sklearn {row.Proba[i]:F6}.");
                }
            }
        }

        // ── Internal tree representation ─────────────────────────

        private sealed class Tree
        {
            private readonly int[] _feature, _left, _right;
            private readonly double[] _threshold;
            private readonly (int cls, double p)[][] _leaf;

            public Tree(TreeFile t, int classCount, int featureCount)
            {
                int n = t.Feature.Length;
                if (t.Threshold.Length != n || t.Left.Length != n || t.Right.Length != n || t.Values.Count != n)
                    throw new InvalidDataException("Tree arrays have mismatched lengths.");
                _feature = t.Feature; _threshold = t.Threshold; _left = t.Left; _right = t.Right;
                _leaf = new (int, double)[n][];
                for (int i = 0; i < n; i++)
                {
                    if (_feature[i] == -1)
                    {
                        var v = t.Values[i];
                        var pairs = new (int, double)[v.Count / 2];
                        for (int k = 0; k < pairs.Length; k++)
                        {
                            int cls = (int)v[2 * k];
                            if (cls < 0 || cls >= classCount) throw new InvalidDataException("Leaf class out of range.");
                            pairs[k] = (cls, v[2 * k + 1]);
                        }
                        _leaf[i] = pairs;
                    }
                    else
                    {
                        if (_feature[i] < 0 || _feature[i] >= featureCount ||
                            _left[i] <= i || _right[i] <= i || _left[i] >= n || _right[i] >= n)
                            throw new InvalidDataException("Invalid split node.");
                        _leaf[i] = Array.Empty<(int, double)>();
                    }
                }
            }

            public void AddLeafProbs(IReadOnlyList<float> x, double[] sum)
            {
                int i = 0;
                while (_feature[i] != -1)
                    i = (double)x[_feature[i]] <= _threshold[i] ? _left[i] : _right[i];
                foreach (var (cls, p) in _leaf[i]) sum[cls] += p;
            }
        }

        // ── JSON schema ──────────────────────────────────────────

        private sealed class ForestFile
        {
            [JsonPropertyName("format")]     public string Format { get; set; } = "";
            [JsonPropertyName("n_features")] public int NFeatures { get; set; }
            [JsonPropertyName("labels")]     public List<string> Labels { get; set; } = new();
            [JsonPropertyName("prev_app_labels")] public List<string>? PrevAppLabels { get; set; }
            [JsonPropertyName("trees")]      public List<TreeFile> Trees { get; set; } = new();
            [JsonPropertyName("metrics")]    public JsonElement? Metrics { get; set; }
            [JsonPropertyName("trained_at")] public string? TrainedAt { get; set; }
            [JsonPropertyName("parity")]     public List<ParityRow>? Parity { get; set; }
        }

        private sealed class TreeFile
        {
            [JsonPropertyName("feature")]   public int[] Feature { get; set; } = Array.Empty<int>();
            [JsonPropertyName("threshold")] public double[] Threshold { get; set; } = Array.Empty<double>();
            [JsonPropertyName("left")]      public int[] Left { get; set; } = Array.Empty<int>();
            [JsonPropertyName("right")]     public int[] Right { get; set; } = Array.Empty<int>();
            [JsonPropertyName("values")]    public List<List<double>> Values { get; set; } = new();
        }

        private sealed class ParityRow
        {
            [JsonPropertyName("x")]     public float[] X { get; set; } = Array.Empty<float>();
            [JsonPropertyName("proba")] public double[] Proba { get; set; } = Array.Empty<double>();
        }
    }
}
