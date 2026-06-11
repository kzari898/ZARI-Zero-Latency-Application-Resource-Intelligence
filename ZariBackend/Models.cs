// ============================================================
//  Models.cs  –  EF Core entity definitions + ZariContext
//  v2: adds AppSetting, PredictionSchedule, InferenceRecord,
//      extended ContextLog, and AppSnapshot (ML training data).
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

        public ZariContext()
        {
            Database.EnsureCreated();
        }

        protected override void OnConfiguring(DbContextOptionsBuilder options)
        {
            string dbPath = Path.Combine(AppContext.BaseDirectory, "zari.db");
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
}