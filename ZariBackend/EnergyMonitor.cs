// ============================================================
//  EnergyMonitor.cs  –  Module 10
//  Tracks estimated CPU power draw and calculates energy
//  savings when Green Mode is active vs. normal operation.
// ============================================================

using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;

namespace ZariBackend
{
    public class EnergySnapshot
    {
        public double   EstimatedWatts      { get; init; }
        public double   CumulativeSavingsWh { get; init; }
        public double   CpuUsagePercent     { get; init; }
        public int      TotalPredictions    { get; init; }
        public int      CorrectPredictions  { get; init; }
        public DateTime SampledAt           { get; init; }

        public override string ToString() =>
            $"Power: {EstimatedWatts:F1}W | Savings: {CumulativeSavingsWh:F3}Wh | CPU: {CpuUsagePercent:F1}%";
    }

    [SupportedOSPlatform("windows")]
    public class EnergyMonitor
    {
        // Typical desktop TDP assumptions
        private const double BaseIdleTdpW  = 15.0;  // Idle CPU watts
        private const double MaxTdpW       = 95.0;  // Full-load TDP
        private const double GreenSavingPct = 0.35; // Green Mode saves ~35 %

        private double   _cumulativeSavingsWh;
        private int      _totalPredictions;
        private int      _correctPredictions;
        private DateTime _lastSample = DateTime.Now;
        private double   _lastWatts;

        private PerformanceCounter? _cpuCounter;

        public EnergyMonitor()
        {
            if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) return;
            try
            {
                _cpuCounter = new PerformanceCounter(
                    "Processor", "% Processor Time", "_Total", readOnly: true);
                _cpuCounter.NextValue(); // pre-warm
            }
            catch { _cpuCounter = null; }
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>
        /// Sample current CPU usage and estimate power draw.
        /// Call this on every monitoring tick.
        /// </summary>
        public EnergySnapshot GetEnergyUsage()
        {
            double cpuPct = ReadCpuPercent();

            // Linear interpolation: idle → full load
            double watts = BaseIdleTdpW + (MaxTdpW - BaseIdleTdpW) * (cpuPct / 100.0);
            _lastWatts = watts;

            // Accumulate energy since last sample
            double elapsed = (DateTime.Now - _lastSample).TotalHours;
            _cumulativeSavingsWh += 0; // updated by CalculateEnergySavings
            _lastSample = DateTime.Now;

            return new EnergySnapshot
            {
                EstimatedWatts      = Math.Round(watts, 2),
                CumulativeSavingsWh = Math.Round(_cumulativeSavingsWh, 4),
                CpuUsagePercent     = Math.Round(cpuPct, 1),
                TotalPredictions    = _totalPredictions,
                CorrectPredictions  = _correctPredictions,
                SampledAt           = DateTime.Now,
            };
        }

        /// <summary>
        /// Calculate how much energy (Wh) was saved by running in Green Mode
        /// during the last <paramref name="intervalHours"/> hours.
        /// Adds the saving to the cumulative counter.
        /// </summary>
        public double CalculateEnergySavings(double intervalHours = 1.0 / 360.0)
        {
            // Savings = the reduction in wattage × time
            double savedWatts = _lastWatts * GreenSavingPct;
            double savedWh    = savedWatts * intervalHours;
            _cumulativeSavingsWh += savedWh;
            return savedWh;
        }

        /// <summary>Record a prediction outcome for accuracy tracking.</summary>
        public void RecordPrediction(bool wasCorrect)
        {
            _totalPredictions++;
            if (wasCorrect) _correctPredictions++;
        }

        // ── Properties ───────────────────────────────────────────
        public int    TotalPredictions    => _totalPredictions;
        public int    CorrectPredictions  => _correctPredictions;
        public double CumulativeSavingsWh => _cumulativeSavingsWh;

        // ── Private helpers ──────────────────────────────────────

        private double ReadCpuPercent()
        {
            if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
                return 30.0;
            try
            {
                if (_cpuCounter is not null)
                {
                    Thread.Sleep(100);
                    return _cpuCounter.NextValue();
                }
            }
            catch { /* fall through */ }
            return 30.0; // default estimate
        }
    }
}
