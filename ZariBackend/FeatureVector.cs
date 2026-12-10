// ============================================================
//  FeatureVector.cs
//  Builds the 14-feature input exactly like build_features() in
//  scripts/auto_retrain_service.py. Keep the two in lock-step:
//  same order, same clip bounds, same defaults for missing values.
// ============================================================

namespace ZariBackend
{
    /// <summary>Raw context readings, as stored in ContextSnapshots.</summary>
    public sealed record RawContext
    {
        public DateTime Timestamp            { get; init; } = DateTime.Now;
        public bool     WifiConnected        { get; init; }
        public double?  WifiSignalDbm        { get; init; }
        public bool     BluetoothEnabled     { get; init; }
        public int      BluetoothDeviceCount { get; init; }
        public double?  BatteryPercent       { get; init; }
        public bool     IsCharging           { get; init; }
        public double?  CpuTemperatureC      { get; init; }
        public double?  RamUsagePercent      { get; init; }
        public int      ForegroundAppCount   { get; init; } = 1;
    }

    public static class FeatureVector
    {
        public const int Length = 14;

        public static float[] Build(RawContext c)
        {
            int hour = c.Timestamp.Hour;
            int dow  = c.Timestamp.DayOfWeek == DayOfWeek.Sunday ? 7 : (int)c.Timestamp.DayOfWeek; // 1=Mon..7=Sun
            bool weekend = c.Timestamp.DayOfWeek is DayOfWeek.Saturday or DayOfWeek.Sunday;

            // Defaults match normalize_clean()/build_features() fill values.
            double[] v =
            {
                Norm(hour, 0, 23),                               // 0  hour_of_day
                Norm(dow, 1, 7),                                 // 1  day_of_week
                weekend ? 1 : 0,                                 // 2  is_weekend
                c.WifiConnected ? 1 : 0,                         // 3  wifi_connected
                Norm(c.WifiSignalDbm ?? -80, -100, -30),         // 4  wifi_signal_dbm
                c.BluetoothEnabled ? 1 : 0,                      // 5  bluetooth_enabled
                Norm(Math.Clamp(c.BluetoothDeviceCount, 0, 50), 0, 10), // 6
                Norm(c.BatteryPercent ?? 100, 0, 100),           // 7  battery_percent
                c.IsCharging ? 1 : 0,                            // 8  is_charging
                Norm(c.CpuTemperatureC ?? 45, 20, 100),          // 9  cpu_temperature_c
                Norm(c.RamUsagePercent ?? 50, 0, 100),           // 10 ram_usage_percent
                Norm(c.ForegroundAppCount, 0, 50),               // 11 foreground_app_count
                Math.Sin(2 * Math.PI * hour / 24),               // 12 sin(hour)
                Math.Cos(2 * Math.PI * hour / 24),               // 13 cos(hour)
            };

            var f = new float[Length];
            for (int i = 0; i < Length; i++) f[i] = (float)v[i];
            return f;
        }

        /// <summary>
        /// Switch-trained forest: the 14 context inputs, then a one-hot of the app being left (prev1)
        /// and one of the app before it (prev2), both over <paramref name="prevLabels"/>
        /// (build_features with prev_labels; "none" = all zeros).
        /// </summary>
        public static float[] BuildWithHistory(RawContext c, IReadOnlyList<string> prevLabels, string prev1, string prev2)
        {
            int n = prevLabels.Count;
            var f = new float[Length + 2 * n];
            Array.Copy(Build(c), f, Length);
            for (int i = 0; i < n; i++)
            {
                if (prevLabels[i] == prev1) f[Length + i] = 1;
                if (prevLabels[i] == prev2) f[Length + n + i] = 1;
            }
            return f;
        }

        private static double Norm(double x, double lo, double hi) =>
            (Math.Clamp(x, lo, hi) - lo) / (hi - lo);
    }
}
