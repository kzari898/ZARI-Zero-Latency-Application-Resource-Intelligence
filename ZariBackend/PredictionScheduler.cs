// ============================================================
//  PredictionScheduler.cs  –  Module 2
//  Manages blocked time windows for ZARI predictions.
//  Schedules are stored in the prediction_schedules table.
//  IsPredictionAllowed() is checked before every inference run.
// ============================================================

using Microsoft.EntityFrameworkCore;

namespace ZariBackend
{
    public class PredictionScheduler
    {
        private readonly ZariContext _db;

        public PredictionScheduler(ZariContext db)
        {
            _db = db;
        }

        // ── CRUD ─────────────────────────────────────────────────

        /// <summary>
        /// Add a new blocked schedule.
        /// DayOfWeek: 1=Monday … 7=Sunday (ISO 8601).
        /// </summary>
        public async Task AddSchedule(int dayOfWeek, TimeSpan startTime, TimeSpan endTime)
        {
            if (endTime <= startTime)
                throw new ArgumentException("EndTime must be after StartTime.");

            var schedule = new PredictionSchedule
            {
                Id          = Guid.NewGuid().ToString(),
                DayOfWeek   = dayOfWeek,
                StartHour   = startTime.Hours,
                StartMinute = startTime.Minutes,
                EndHour     = endTime.Hours,
                EndMinute   = endTime.Minutes,
                IsEnabled   = true,
            };

            _db.PredictionSchedules.Add(schedule);
            await _db.SaveChangesAsync();
            Console.WriteLine($"[Scheduler] ✅ Schedule added: Day={dayOfWeek} {startTime:hh\\:mm}–{endTime:hh\\:mm}");
        }

        /// <summary>Remove a schedule by its GUID id.</summary>
        public async Task RemoveSchedule(string id)
        {
            var item = await _db.PredictionSchedules.FindAsync(id);
            if (item is null)
            {
                Console.WriteLine($"[Scheduler] ⚠️  Schedule {id} not found.");
                return;
            }
            _db.PredictionSchedules.Remove(item);
            await _db.SaveChangesAsync();
            Console.WriteLine($"[Scheduler] 🗑️  Schedule {id} removed.");
        }

        /// <summary>Return all stored schedules ordered by day + start time.</summary>
        public async Task<List<PredictionSchedule>> GetSchedules()
        {
            return await _db.PredictionSchedules
                .AsNoTracking()
                .OrderBy(s => s.DayOfWeek)
                .ThenBy(s => s.StartHour)
                .ThenBy(s => s.StartMinute)
                .ToListAsync();
        }

        /// <summary>
        /// Returns true if prediction is ALLOWED at <paramref name="currentTime"/>.
        /// Returns false if the current time falls inside any enabled blocked window.
        /// </summary>
        /// <summary>
        /// Schedules made in the Flutter Scheduler (zari_settings.json). When set,
        /// they are the user's schedules and replace the engine's own table.
        /// </summary>
        public IReadOnlyList<ScheduleRule>? ExternalRules { get; set; }

        public async Task<bool> IsPredictionAllowed(DateTime currentTime)
        {
            if (ExternalRules != null)
            {
                var hit = ExternalRules.FirstOrDefault(r => r.Blocks(currentTime));
                if (hit != null)
                    Console.WriteLine($"[Scheduler] 🚫 Prediction BLOCKED by schedule (Day={hit.Day}, " +
                                      $"{hit.StartMinute / 60:D2}:{hit.StartMinute % 60:D2}–{hit.EndMinute / 60:D2}:{hit.EndMinute % 60:D2})");
                return hit == null;
            }
            var schedules = await GetSchedules();

            int isoDay   = (int)currentTime.DayOfWeek; // Sun=0 … Sat=6
            // Convert to ISO: Mon=1 … Sun=7
            int isoDay7  = isoDay == 0 ? 7 : isoDay;
            int nowMinutes = currentTime.Hour * 60 + currentTime.Minute;

            foreach (var s in schedules)
            {
                if (!s.IsEnabled) continue;
                if (s.DayOfWeek != isoDay7) continue;

                int startMin = s.StartHour * 60 + s.StartMinute;
                int endMin   = s.EndHour   * 60 + s.EndMinute;

                if (nowMinutes >= startMin && nowMinutes < endMin)
                {
                    Console.WriteLine($"[Scheduler] 🚫 Prediction BLOCKED by schedule (Day={s.DayOfWeek}, " +
                                      $"{s.StartHour:D2}:{s.StartMinute:D2}–{s.EndHour:D2}:{s.EndMinute:D2})");
                    return false; // blocked
                }
            }

            return true; // allowed
        }
    }
}
