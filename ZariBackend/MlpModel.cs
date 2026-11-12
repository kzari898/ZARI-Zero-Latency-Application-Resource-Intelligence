// ============================================================
//  MlpModel.cs
//  Runs the Keras network exported by auto_retrain_service.py
//  (zari_mlp.json, format "zari-mlp-v1") in plain C#.
//
//  This is the same deep neural network that ships to Flutter as
//  zari_rf.tflite (12 inputs -> 128 -> 64 -> 32 -> softmax). In the
//  engine it is the second, independent opinion: it checks every
//  forest prediction and takes over if the forest is missing,
//  rejected, or measurably worse on live outcomes (see ModelHealth).
//
//  Like ForestModel, the file carries parity rows (Keras outputs);
//  a file this code does not reproduce is rejected on load.
// ============================================================

using System.Text.Json;
using System.Text.Json.Serialization;

namespace ZariBackend
{
    public sealed class MlpModel
    {
        public const string Format = "zari-mlp-v1";
        public const double ParityTolerance = 1e-3;   // float32 Keras vs float64 here

        public IReadOnlyList<string> Labels { get; }
        public int FeatureCount { get; }
        public string TrainedAt { get; }
        public JsonElement? Metrics { get; }
        public int LayerCount => _layers.Length;

        private readonly Layer[] _layers;

        private MlpModel(MlpFile f)
        {
            Labels       = f.Labels;
            FeatureCount = f.NFeatures;
            TrainedAt    = f.TrainedAt ?? "";
            Metrics      = f.Metrics;
            _layers      = f.Layers.Select(l => new Layer(l)).ToArray();

            int width = FeatureCount;
            foreach (var l in _layers)
            {
                if (l.In != width) throw new InvalidDataException($"Layer expects {l.In} inputs, previous layer gives {width}.");
                width = l.Out;
            }
            if (width != Labels.Count)
                throw new InvalidDataException($"Network outputs {width} values for {Labels.Count} labels.");
            if (_layers[^1].Activation != "softmax")
                throw new InvalidDataException("Last layer must be softmax.");
        }

        public static MlpModel Load(string path) => Parse(File.ReadAllText(path));

        public static MlpModel Parse(string json)
        {
            var f = JsonSerializer.Deserialize<MlpFile>(json) ?? throw new InvalidDataException("Empty MLP file.");
            if (f.Format != Format) throw new InvalidDataException($"Unsupported MLP format '{f.Format}', expected '{Format}'.");
            if (f.Labels.Count == 0 || f.Layers.Count == 0 || f.NFeatures <= 0)
                throw new InvalidDataException("MLP has no labels, layers or features.");
            var m = new MlpModel(f);
            m.VerifyParity(f.Parity);
            return m;
        }

        /// <summary>Class probabilities. Uses the first <see cref="FeatureCount"/> values of x (the 14-feature vector works).</summary>
        public double[] PredictProba(IReadOnlyList<float> x)
        {
            if (x.Count < FeatureCount)
                throw new ArgumentException($"Expected at least {FeatureCount} features, got {x.Count}.");
            var a = new double[FeatureCount];
            for (int i = 0; i < FeatureCount; i++) a[i] = x[i];
            foreach (var l in _layers) a = l.Forward(a);
            return a;
        }

        private void VerifyParity(List<ParityRow>? rows)
        {
            if (rows == null || rows.Count == 0)
                throw new InvalidDataException("MLP file has no parity rows; refusing to run an unverified model.");
            foreach (var row in rows)
            {
                var got = PredictProba(row.X);
                for (int i = 0; i < got.Length; i++)
                    if (Math.Abs(got[i] - row.Proba[i]) > ParityTolerance)
                        throw new InvalidDataException(
                            $"MLP parity check failed: class '{Labels[i]}' got {got[i]:F6}, Keras {row.Proba[i]:F6}.");
            }
        }

        private sealed class Layer
        {
            public readonly int In, Out;
            public readonly string Activation;
            private readonly double[][] _w;   // [out][in]
            private readonly double[] _b;

            public Layer(LayerFile f)
            {
                _w = f.Weights; _b = f.Bias; Activation = f.Activation;
                Out = _w.Length;
                In  = Out > 0 ? _w[0].Length : 0;
                if (Out == 0 || _b.Length != Out || _w.Any(r => r.Length != In))
                    throw new InvalidDataException("Dense layer has inconsistent shapes.");
                if (Activation is not ("relu" or "softmax" or "linear"))
                    throw new InvalidDataException($"Unsupported activation '{Activation}'.");
            }

            public double[] Forward(double[] x)
            {
                var y = new double[Out];
                for (int o = 0; o < Out; o++)
                {
                    double s = _b[o];
                    var w = _w[o];
                    for (int i = 0; i < In; i++) s += w[i] * x[i];
                    y[o] = Activation == "relu" ? Math.Max(0, s) : s;
                }
                if (Activation == "softmax")
                {
                    double max = y.Max(), sum = 0;
                    for (int o = 0; o < Out; o++) { y[o] = Math.Exp(y[o] - max); sum += y[o]; }
                    for (int o = 0; o < Out; o++) y[o] /= sum;
                }
                return y;
            }
        }

        private sealed class MlpFile
        {
            [JsonPropertyName("format")]     public string Format { get; set; } = "";
            [JsonPropertyName("n_features")] public int NFeatures { get; set; }
            [JsonPropertyName("labels")]     public List<string> Labels { get; set; } = new();
            [JsonPropertyName("layers")]     public List<LayerFile> Layers { get; set; } = new();
            [JsonPropertyName("metrics")]    public JsonElement? Metrics { get; set; }
            [JsonPropertyName("trained_at")] public string? TrainedAt { get; set; }
            [JsonPropertyName("parity")]     public List<ParityRow>? Parity { get; set; }
        }

        private sealed class LayerFile
        {
            [JsonPropertyName("activation")] public string Activation { get; set; } = "";
            [JsonPropertyName("weights")]    public double[][] Weights { get; set; } = Array.Empty<double[]>();
            [JsonPropertyName("bias")]       public double[] Bias { get; set; } = Array.Empty<double>();
        }

        private sealed class ParityRow
        {
            [JsonPropertyName("x")]     public float[] X { get; set; } = Array.Empty<float>();
            [JsonPropertyName("proba")] public double[] Proba { get; set; } = Array.Empty<double>();
        }
    }
}
