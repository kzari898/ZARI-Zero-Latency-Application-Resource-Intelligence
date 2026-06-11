// ============================================================
//  DashboardManager.cs  –  Module 7
//  Aggregates data from all ZARI modules into a single
//  snapshot that the Flutter frontend can request via HTTP
//  or the shared SQLite database.
// ============================================================

namespace ZariBackend
{
    public class DashboardSnapshot
    {
        public DateTime  Timestamp          { get; set; }
        // System
        public double    CpuUsagePercent    { get; set; }
        public double    RamUsagePercent    { get; set; }
        public double    AvailableRamGb     { get; set; }
        // Prediction
        public string    LastPredictedApp   { get; set; } = string.Empty;
        public double    PredictionAccuracy { get; set; }
        public double    PredictionConfidence { get; set; }
        // Green Mode
        public bool      IsGreenModeActive  { get; set; }
        // Energy
        public double    EstimatedWatts     { get; set; }
        public double    EnergySavingsWh    { get; set; }
        // Activity
        public int       TotalPredictions   { get; set; }
        public int       CorrectPredictions { get; set; }
        public string    ActiveWifi         { get; set; } = string.Empty;
    }

    public class DashboardManager
    {
        private readonly ZariContext         _db;
        private readonly ResourceSafetyGuard _safety;
        private readonly PredictionEngine    _engine;
        private readonly GreenModeManager    _greenMode;
        private readonly EnergyMonitor       _energy;

        public DashboardManager(
            ZariContext         db,
            ResourceSafetyGuard safety,
            PredictionEngine    engine,
            GreenModeManager    greenMode,
            EnergyMonitor       energy)
        {
            _db        = db;
            _safety    = safety;
            _engine    = engine;
            _greenMode = greenMode;
            _energy    = energy;
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>Build and return a full dashboard snapshot.</summary>
        public async Task<DashboardSnapshot> GetSystemStats()
        {
            var resources  = _safety.GetSystemResources();
            var energy     = _energy.GetEnergyUsage();
            var isGreen    = await _greenMode.IsGreenModeActive();

            return new DashboardSnapshot
            {
                Timestamp            = DateTime.Now,
                CpuUsagePercent      = resources.CpuUsagePercent,
                RamUsagePercent      = resources.MemoryUsagePercent,
                AvailableRamGb       = resources.AvailableRamGb,
                LastPredictedApp     = _engine.GetLastPrediction(),
                PredictionConfidence = _engine.GetPredictionConfidence(),
                PredictionAccuracy   = await GetPredictionAccuracy(),
                IsGreenModeActive    = isGreen,
                EstimatedWatts       = energy.EstimatedWatts,
                EnergySavingsWh      = energy.CumulativeSavingsWh,
                TotalPredictions     = energy.TotalPredictions,
                CorrectPredictions   = energy.CorrectPredictions,
                ActiveWifi           = resources.SampledAt.ToString("HH:mm:ss"),
            };
        }

        /// <summary>
        /// Prediction accuracy = correct / total (from inference_history table).
        /// Returns 0 if no records exist yet.
        /// </summary>
        public Task<double> GetPredictionAccuracy()
        {
            try
            {
                var total   = _db.InferenceHistory.Count();
                if (total == 0) return Task.FromResult(0.0);
                var correct = _db.InferenceHistory.Count(r => r.WasCorrect == 1);
                return Task.FromResult(Math.Round((double)correct / total, 4));
            }
            catch
            {
                return Task.FromResult(0.0);
            }
        }

        /// <summary>Delegate energy stats to the EnergyMonitor.</summary>
        public EnergySnapshot GetEnergyUsage() => _energy.GetEnergyUsage();

        /// <summary>Print a formatted summary to the console.</summary>
        public async Task PrintSummary()
        {
            var snap = await GetSystemStats();
            Console.WriteLine("┌──────────────────── ZARI DASHBOARD ────────────────────┐");
            Console.WriteLine($"│ {snap.Timestamp:HH:mm:ss}  CPU: {snap.CpuUsagePercent,5:F1}%  RAM: {snap.RamUsagePercent,5:F1}%           │");
            Console.WriteLine($"│ Prediction: {snap.LastPredictedApp,-12} ({snap.PredictionConfidence:P0})               │");
            Console.WriteLine($"│ Accuracy: {snap.PredictionAccuracy:P1}   Green Mode: {(snap.IsGreenModeActive ? "ON " : "OFF")}            │");
            Console.WriteLine($"│ Power: {snap.EstimatedWatts,5:F1}W   Savings: {snap.EnergySavingsWh,6:F3} Wh           │");
            Console.WriteLine("└─────────────────────────────────────────────────────────┘");
        }
    }
}
