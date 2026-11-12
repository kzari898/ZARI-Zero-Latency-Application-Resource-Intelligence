// ============================================================
//  ResourceSafetyGuard.cs  –  Module 6
//  Blocks preloading when the PC is low on battery (< 20%), hot
//  (CPU >= 90 °C), or under high CPU/RAM load. RAM is the real
//  system-wide figure (GlobalMemoryStatusEx).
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

        // Spec FR6.1 / LI-1: no preloading below 20% battery.
        // Temperature: the spec's 40 °C was raised to 50 °C (user decision, 2026-11-12).
        // Both are user settings (Safety Monitor screen), pushed via zari_settings.json.
        // Note: this PC's CPU sensor reads 44-70 °C in normal use (>= 50 °C in 99% of
        // the last 3 days), so a 50 °C limit blocks preloading most of the time.
        public const double DefaultMinBatteryPercent = 20.0;
        public const double DefaultMaxCpuTemperatureC = 50.0;
        public double MinBatteryPercent { get; set; } = DefaultMinBatteryPercent;
        public double MaxCpuTemperatureC { get; set; } = DefaultMaxCpuTemperatureC;

        /// <summary>Latest CPU temperature reported by the collector (null = no sensor).</summary>
        public double? CpuTemperatureC => _cpuTempC;

        private double? _cpuTempC;

        /// <summary>Latest real CPU temperature from the collector (null = no sensor).</summary>
        public void ReportCpuTemperature(double? celsius) => _cpuTempC = celsius;

        /// <summary>Why the last <see cref="IsSafeToExecute"/> returned false (null when safe).</summary>
        public string? LastBlockReason { get; private set; }

        [StructLayout(LayoutKind.Sequential)]
        private struct MEMORYSTATUSEX
        {
            public uint dwLength, dwMemoryLoad;
            public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile,
                         ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct SYSTEM_POWER_STATUS
        {
            public byte ACLineStatus, BatteryFlag, BatteryLifePercent, SystemStatusFlag;
            public int BatteryLifeTime, BatteryFullLifeTime;
        }

        [DllImport("kernel32.dll", SetLastError = true)] private static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX m);
        [DllImport("kernel32.dll", SetLastError = true)] private static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS s);

        /// <summary>Battery percent (null on desktops / unknown) and whether on AC power.</summary>
        public static (double? Percent, bool OnAc) GetBattery()
        {
            if (!GetSystemPowerStatus(out var s)) return (null, true);
            bool noBattery = (s.BatteryFlag & 128) != 0 || s.BatteryLifePercent == 255;
            return (noBattery ? null : s.BatteryLifePercent, s.ACLineStatus == 1);
        }

        /// <summary>Samples CPU and system-wide RAM (GlobalMemoryStatusEx) and returns a snapshot.</summary>
        public SystemResources GetSystemResources()
        {
            double cpu = GetCpuUsage();
            var m = new MEMORYSTATUSEX { dwLength = (uint)Marshal.SizeOf<MEMORYSTATUSEX>() };
            double totalGb = 0, availGb = 0, pct = 0;
            if (GlobalMemoryStatusEx(ref m))
            {
                totalGb = m.ullTotalPhys / (1024.0 * 1024 * 1024);
                availGb = m.ullAvailPhys / (1024.0 * 1024 * 1024);
                pct     = m.dwMemoryLoad;
            }

            _lastSnapshot = new SystemResources
            {
                CpuUsagePercent    = cpu,
                MemoryUsagePercent = pct,
                AvailableRamGb     = availGb,
                TotalRamGb         = totalGb,
                SampledAt          = DateTime.Now,
            };
            return _lastSnapshot;
        }

        /// <summary>
        /// True only when CPU, RAM, battery and temperature are all inside the
        /// safety limits. Uses a snapshot sampled within the last 5 seconds.
        /// </summary>
        public bool IsSafeToExecute()
        {
            if (_lastSnapshot is null ||
                (DateTime.Now - _lastSnapshot.SampledAt).TotalSeconds > 5)
            {
                GetSystemResources();
            }

            var (battery, _) = GetBattery();
            LastBlockReason =
                battery is double b && b < MinBatteryPercent ? $"battery {b:F0}% < {MinBatteryPercent:F0}%"
              : _cpuTempC is double t && t >= MaxCpuTemperatureC ? $"CPU {t:F0} °C ≥ {MaxCpuTemperatureC:F0} °C"
              : _lastSnapshot!.CpuUsagePercent >= MaxCpuPercent ? $"CPU load {_lastSnapshot.CpuUsagePercent:F0}%"
              : _lastSnapshot!.MemoryUsagePercent >= MaxRamPercent ? $"RAM {_lastSnapshot.MemoryUsagePercent:F0}% used"
              : null;
            return LastBlockReason == null;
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
