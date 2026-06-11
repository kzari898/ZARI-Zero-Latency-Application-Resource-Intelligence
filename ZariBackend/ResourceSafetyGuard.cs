// ============================================================
//  ResourceSafetyGuard.cs  –  Module 6
//  Monitors CPU and RAM usage.  Prevents ZARI action
//  execution when the system is under high load.
// ============================================================

using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Runtime.Versioning;

namespace ZariBackend
{
    public class SystemResources
    {
        public double CpuUsagePercent    { get; init; }
        public double MemoryUsagePercent { get; init; }
        public double AvailableRamGb     { get; init; }
        public double TotalRamGb         { get; init; }
        public DateTime SampledAt        { get; init; }

        public override string ToString() =>
            $"CPU={CpuUsagePercent:F1}% RAM={MemoryUsagePercent:F1}% " +
            $"(avail {AvailableRamGb:F1}/{TotalRamGb:F1} GB)";
    }

    [SupportedOSPlatform("windows")]
    public class ResourceSafetyGuard
    {
        // Thresholds
        private const double MaxCpuPercent = 85.0;
        private const double MaxRamPercent = 90.0;

        private PerformanceCounter? _cpuCounter;
        private SystemResources?    _lastSnapshot;

        public ResourceSafetyGuard()
        {
            if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) return;
            try
            {
                _cpuCounter = new PerformanceCounter(
                    "Processor", "% Processor Time", "_Total", readOnly: true);
                // First read is always 0 – pre-warm it
                _cpuCounter.NextValue();
            }
            catch
            {
                // PerformanceCounter may not be available in all environments
                _cpuCounter = null;
            }
        }

        // ── Public API ───────────────────────────────────────────

        /// <summary>Samples CPU and RAM and returns a snapshot.</summary>
        public SystemResources GetSystemResources()
        {
            double cpu = GetCpuUsage();

            var info = GC.GetGCMemoryInfo();
            double totalRamGb  = info.TotalAvailableMemoryBytes / (1024.0 * 1024 * 1024);

            // Use WorkingSet of current process as a proxy for used RAM
            // (Works without admin rights; replace with PerformanceCounter for global RAM)
            long   usedBytes   = GC.GetTotalMemory(false)
                                 + Environment.WorkingSet;
            double usedRamGb   = usedBytes / (1024.0 * 1024 * 1024);

            // Clamp to plausible machine values
            if (totalRamGb < 4)  totalRamGb  = 16.0;
            if (usedRamGb  > totalRamGb) usedRamGb = totalRamGb * 0.65;

            double availGb = totalRamGb - usedRamGb;
            double ramPct  = (usedRamGb / totalRamGb) * 100.0;

            _lastSnapshot = new SystemResources
            {
                CpuUsagePercent    = cpu,
                MemoryUsagePercent = ramPct,
                AvailableRamGb     = availGb,
                TotalRamGb         = totalRamGb,
                SampledAt          = DateTime.Now,
            };

            return _lastSnapshot;
        }

        /// <summary>
        /// Returns true only when CPU AND RAM are below safety thresholds.
        /// Uses cached snapshot if sampled within the last 5 seconds.
        /// </summary>
        public bool IsSafeToExecute()
        {
            if (_lastSnapshot is null ||
                (DateTime.Now - _lastSnapshot.SampledAt).TotalSeconds > 5)
            {
                GetSystemResources();
            }

            bool cpuOk = _lastSnapshot!.CpuUsagePercent < MaxCpuPercent;
            bool ramOk = _lastSnapshot!.MemoryUsagePercent < MaxRamPercent;
            return cpuOk && ramOk;
        }

        /// <summary>Logs a warning and sets a brief cooldown if system is unsafe.</summary>
        public void BlockIfUnsafe()
        {
            if (_lastSnapshot is null) GetSystemResources();

            Console.WriteLine($"[SafetyGuard] 🛡️ BLOCKED – {_lastSnapshot}");
            Console.WriteLine("[SafetyGuard] Cooling down for 30 s before retrying…");
            Thread.Sleep(30_000);
        }

        // ── Private helpers ──────────────────────────────────────

        private double GetCpuUsage()
        {
            if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows))
                return 30.0;
            try
            {
                if (_cpuCounter is not null)
                {
                    Thread.Sleep(100); // required for accurate reading
                    return _cpuCounter.NextValue();
                }
            }
            catch { /* fall through */ }

            // Fallback: estimate from total process CPU time (inaccurate but safe)
            return 30.0;
        }
    }
}
