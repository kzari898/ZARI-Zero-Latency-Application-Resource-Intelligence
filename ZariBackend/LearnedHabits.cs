// ============================================================
//  LearnedHabits.cs
//  What the engine's forest has learned, for the app's "Engine
//  learned" screen (Documents\ZARI_Data\learned.json): the apps it
//  knows and the app it expects at six times of day on a weekday
//  and a weekend day, in the current context (Wi-Fi, battery, RAM,
//  and the last 2 apps for a switch-trained forest).
// ============================================================

using System.Text.Json;
using System.Text.Json.Nodes;

namespace ZariBackend
{
    public static class LearnedHabits
    {
        private static readonly (string Name, int Hour)[] Times =
            { ("Early", 6), ("Morning", 9), ("Midday", 12), ("Afternoon", 15), ("Evening", 19), ("Night", 23) };

        // 9 Dec 2026 is a Wednesday, 12 Dec 2026 a Saturday; the model only sees hour and weekday.
        private static readonly (string Name, DateTime Day)[] Days =
            { ("Weekdays", new DateTime(2026, 12, 9)), ("Weekends", new DateTime(2026, 12, 12)) };

        public static JsonObject Build(ForestModel forest, RawContext now, string prev1, string prev2)
        {
            var cells = new JsonArray();
            foreach (var (day, date) in Days)
            foreach (var (time, hour) in Times)
            {
                var raw = now with { Timestamp = date.AddHours(hour) };
                var x = forest.PrevAppLabels is { } prev
                    ? FeatureVector.BuildWithHistory(raw, prev, prev1, prev2)
                    : FeatureVector.Build(raw);
                var top = forest.PredictProba(x).Select((p, i) => (App: forest.Labels[i], P: p))
                    .OrderByDescending(t => t.P).Take(2)
                    .Select(t => (JsonNode)new JsonObject { ["app"] = t.App, ["p"] = Math.Round(t.P, 4) });
                cells.Add(new JsonObject { ["day"] = day, ["time"] = time, ["hour"] = hour, ["top"] = new JsonArray(top.ToArray()) });
            }
            return new JsonObject
            {
                ["trained_at"]   = forest.TrainedAt,
                ["apps"]         = new JsonArray(forest.Labels.Select(l => (JsonNode)l!).ToArray()),
                ["uses_history"] = forest.PrevAppLabels != null,
                ["prev_app"]     = prev1,
                ["prev_app_2"]   = prev2,
                ["written_at"]   = DateTime.Now.ToString("s"),
                ["cells"]        = cells,
            };
        }

        /// <summary>Temp file + rename, so the app never reads half a file.</summary>
        public static void Write(string path, JsonObject doc)
        {
            string tmp = path + ".tmp";
            File.WriteAllText(tmp, doc.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
            File.Move(tmp, path, overwrite: true);
        }
    }
}
