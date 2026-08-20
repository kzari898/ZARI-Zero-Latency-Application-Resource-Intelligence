// ============================================================
//  Models.cs  –  EF Core entity definitions + ZariContext
//  v3: adds ContextSnapshot entity for background ML data collection.
// ============================================================

using Microsoft.EntityFrameworkCore;
using System;
using System.IO;

namespace ZariBackend
{
    // ══════════════════════════════════════════════════════════
    //  DB Context
    // ══════════════════════════════════════════════════════════
    public class ZariContext : DbContext
    {
        public DbSet<ContextLog>          ContextLogs          { get; set; }
        public DbSet<UserPreference>      UserPreferences      { get; set; }
        public DbSet<AppSnapshot>         AppSnapshots         { get; set; }
        public DbSet<AppSetting>          AppSettings          { get; set; }
        public DbSet<PredictionSchedule>  PredictionSchedules  { get; set; }
        public DbSet<InferenceRecord>     InferenceHistory     { get; set; }
        public DbSet<ContextSnapshot>     ContextSnapshots     { get; set; }

        public ZariContext()
        {
            Database.EnsureCreated();
            try
            {
                Database.ExecuteSqlRaw("PRAGMA journal_mode=WAL; PRAGMA busy_timeout=5000;");
            }
            catch { }
        }

        protected override void OnConfiguring(DbContextOptionsBuilder options)
        {
            string docs = Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
            string dbPath = Path.Combine(docs, "ZARI_Data", "zari.db");
            options.UseSqlite($"Data Source={dbPath}");
        }

        protected override void OnModelCreating(ModelBuilder modelBuilder)
        {
            // AppSetting: key is the primary key (string)
            modelBuilder.Entity<AppSetting>()
                .HasKey(s => s.Key);

            // PredictionSchedule: string GUID PK
            modelBuilder.Entity<PredictionSchedule>()
                .HasKey(s => s.Id);

            // InferenceRecord: string GUID PK
            modelBuilder.Entity<InferenceRecord>()
                .HasKey(r => r.Id);

            // ContextSnapshot: string GUID PK
            modelBuilder.Entity<ContextSnapshot>()
                .HasKey(s => s.Id);
        }
    }

    // ══════════════════════════════════════════════════════════
    //  Entities
    // ══════════════════════════════════════════════════════════

    /// <summary>Context snapshot logged every monitoring tick.</summary>
    public class ContextLog
    {
        public int      Id          { get; set; }
        public DateTime Timestamp   { get; set; }
        public string   TriggerType { get; set; } = string.Empty;
        public string   WifiSsid    { get; set; } = string.Empty;

        // Extended fields (v2)
        public string   ActiveApp   { get; set; } = string.Empty;
        public string   SystemState { get; set; } = string.Empty;
        public string   RunningApps { get; set; } = string.Empty; // CSV
    }

    /// <summary>User pinned-app preference.</summary>
    public class UserPreference
    {
        public int    Id      { get; set; }
        public string AppName { get; set; } = string.Empty;
        public bool   IsPinned { get; set; }
    }

    /// <summary>Raw ML training snapshot – one row per 10-second tick.</summary>
    public class AppSnapshot
    {
        public int      Id          { get; set; }
        public DateTime Timestamp   { get; set; }
        public string   WifiSsid    { get; set; } = string.Empty;
        public string   RunningApps { get; set; } = string.Empty; // CSV
    }

    /// <summary>Key–value settings store (green_mode, active_model_path, …).</summary>
    public class AppSetting
    {
        public string Key   { get; set; } = string.Empty;
        public string Value { get; set; } = string.Empty;
    }

    /// <summary>A blocked prediction time window.</summary>
    public class PredictionSchedule
    {
        public string Id          { get; set; } = string.Empty;
        public int    DayOfWeek   { get; set; }   // 1=Mon … 7=Sun
        public int    StartHour   { get; set; }
        public int    StartMinute { get; set; }
        public int    EndHour     { get; set; }
        public int    EndMinute   { get; set; }
        public bool   IsEnabled   { get; set; } = true;
    }

    /// <summary>One inference prediction result, stored for accuracy tracking.</summary>
    public class InferenceRecord
    {
        public string   Id           { get; set; } = string.Empty;
        public string   PredictedApp { get; set; } = string.Empty;
        public double   Confidence   { get; set; }
        public int      WasCorrect   { get; set; } = -1; // -1=unknown, 0=wrong, 1=correct
        public DateTime PredictedAt  { get; set; }
    }

    // ══════════════════════════════════════════════════════════
    //  NEW v3: Context snapshot for ML training data
    //  Columns mirror Flutter's context_snapshots SQLite table.
    //  UserId = "background" when Flutter app is not running.
    // ══════════════════════════════════════════════════════════
    /// <summary>Full context snapshot recorded every N minutes by BackgroundDataCollector.</summary>
    public class ContextSnapshot
    {
        public string   Id                   { get; set; } = Guid.NewGuid().ToString();
        public string   UserId               { get; set; } = "background";
        public string   LoginSessionId       { get; set; } = string.Empty;
        public DateTime CapturedAt           { get; set; }
        public int      HourOfDay            { get; set; }
        public int      DayOfWeek            { get; set; }  // 1=Mon … 7=Sun (Dart convention)
        public int      IsWeekend            { get; set; }  // 0 or 1
        public int      WifiConnected        { get; set; }  // 0 or 1
        public string?  WifiSsid             { get; set; }
        public int?     WifiSignalDbm        { get; set; }  // approx dBm
        public int      IsOfficeNetwork      { get; set; }  // 0 or 1
        public int      BluetoothEnabled     { get; set; }  // 0 or 1
        public int      BluetoothDeviceCount { get; set; }
        public double   BatteryPercent       { get; set; }  // 0–100
        public int      IsCharging           { get; set; }  // 0 or 1
        public double?  CpuTemperature       { get; set; }  // Celsius, null if unavailable
        public double   RamUsagePercent      { get; set; }
        public double   RamUsedGb            { get; set; }
        public double   RamTotalGb           { get; set; }
        public string   ForegroundApps       { get; set; } = "[]";  // JSON array
        public int      ForegroundAppCount   { get; set; }
        public int      SyncedToCloud        { get; set; } = 0;
    }
}