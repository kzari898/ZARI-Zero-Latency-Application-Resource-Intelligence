// ============================================================
//  ModelHealth.cs
//  The backup / checker for the random forest.
//
//  Every tick BOTH models (forest + neural network) make a prediction.
//  Each prediction is scored against what the user really opens next
//  (hit if the app comes to the foreground within the window, miss
//  otherwise), using the same PredictionOutcomeTracker as the hit-rate
//  tile. The last 200 scored outcomes per model are kept on disk
//  (Documents\ZARI_Data\model_health.json).
//
//  Primary model:
//    - the forest, by default;
//    - the neural network if the forest is missing/rejected, or once
//      both have >= MinScored live outcomes and the network's hit rate
//      is >= SwitchMargin higher;
//    - back to the forest when it catches up (it keeps being scored
//      in the background, so it can recover).
// ============================================================

using System.Text.Json;

namespace ZariBackend
{
    public sealed record ModelStats(string Model, int Hits, int Scored)
    {
        public double? HitRate => Scored > 0 ? (double)Hits / Scored : null;
        public override string ToString() =>
            HitRate is double r ? $"{Model} {r:P0} ({Hits}/{Scored})" : $"{Model} – no live outcomes yet";
    }

    public sealed class ModelHealth
    {
        public const string Forest = "forest", Network = "network";
        public const int Window = 200;
        public const int MinScored = 30;
        public const double SwitchMargin = 0.10;

        private readonly string? _path;
        private readonly Dictionary<string, PredictionOutcomeTracker> _trackers = new();
        private readonly Dictionary<string, Queue<int>> _history = new();
        private readonly TimeSpan? _window;

        public string Primary { get; private set; } = Forest;

        public ModelHealth(string? path = null, TimeSpan? window = null, bool persist = true)
        {
            _window = window;
            _path = persist ? path ?? Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data", "model_health.json") : null;
            Load();
        }

        public void OnPrediction(string model, string predictedApp, string activeApp, DateTime at)
        {
            if (!_trackers.TryGetValue(model, out var t))
                _trackers[model] = t = new PredictionOutcomeTracker(_window);
            t.OnPrediction(Guid.NewGuid().ToString(), predictedApp, activeApp, at);
        }

        /// <summary>Scores open predictions of every model against the current foreground app.</summary>
        public void Observe(string activeApp, DateTime now)
        {
            bool changed = false;
            foreach (var (model, t) in _trackers)
            {
                foreach (var (_, outcome) in t.Observe(activeApp, now))
                {
                    if (outcome is not (Outcome.Hit or Outcome.Miss)) continue;
                    if (!_history.TryGetValue(model, out var q)) _history[model] = q = new Queue<int>();
                    q.Enqueue(outcome);
                    while (q.Count > Window) q.Dequeue();
                    changed = true;
                }
            }
            if (changed) Save();
        }

        public ModelStats Stats(string model)
        {
            if (!_history.TryGetValue(model, out var q)) return new ModelStats(model, 0, 0);
            return new ModelStats(model, q.Count(o => o == Outcome.Hit), q.Count);
        }

        /// <summary>Picks the model whose predictions drive preloading. Returns true if it changed.</summary>
        public bool UpdatePrimary(bool forestAvailable, bool networkAvailable)
        {
            string before = Primary;
            if (!forestAvailable) Primary = networkAvailable ? Network : Forest;
            else if (!networkAvailable) Primary = Forest;
            else
            {
                var f = Stats(Forest); var n = Stats(Network);
                bool enough = f.Scored >= MinScored && n.Scored >= MinScored;
                if (Primary == Forest && enough && n.HitRate - f.HitRate >= SwitchMargin) Primary = Network;
                else if (Primary == Network && (!enough || f.HitRate >= n.HitRate)) Primary = Forest;
            }
            if (Primary == before) return false;
            Save();
            return true;
        }

        // ── Persistence ──────────────────────────────────────────

        private sealed class FileShape
        {
            public string Primary { get; set; } = Forest;
            public Dictionary<string, List<int>> History { get; set; } = new();
            public DateTime UpdatedAt { get; set; }
        }

        private void Load()
        {
            if (_path == null || !File.Exists(_path)) return;
            try
            {
                var s = JsonSerializer.Deserialize<FileShape>(File.ReadAllText(_path));
                if (s == null) return;
                Primary = s.Primary is Forest or Network ? s.Primary : Forest;
                foreach (var (m, list) in s.History)
                    _history[m] = new Queue<int>(list.Where(o => o is Outcome.Hit or Outcome.Miss).TakeLast(Window));
            }
            catch (Exception ex) { Console.WriteLine($"[ModelHealth] Could not read {_path}: {ex.Message}"); }
        }

        private void Save()
        {
            if (_path == null) return;
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
                var s = new FileShape
                {
                    Primary = Primary,
                    History = _history.ToDictionary(k => k.Key, k => k.Value.ToList()),
                    UpdatedAt = DateTime.Now,
                };
                string tmp = _path + ".tmp";
                File.WriteAllText(tmp, JsonSerializer.Serialize(s));
                File.Move(tmp, _path, overwrite: true);
            }
            catch (Exception ex) { Console.WriteLine($"[ModelHealth] Save failed: {ex.Message}"); }
        }
    }
}
