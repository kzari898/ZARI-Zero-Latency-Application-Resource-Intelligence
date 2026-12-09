using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public class PreloadPlannerTests
{
    private static readonly string[] Labels = { "edge", "vs code", "spotify", "android studio", "word" };
    private static readonly double[] Probs  = { 0.60, 0.20, 0.10, 0.07, 0.03 };

    private static PreloadSettings Slots(int n, string[]? pinned = null, string[]? black = null) => new()
    {
        MaxPreloadApps = n,
        PinnedApps = (pinned ?? Array.Empty<string>()).ToList(),
        BlacklistedApps = (black ?? Array.Empty<string>()).ToList(),
    };

    [Fact]
    public void Top_list_shown_on_inference_screen_hides_not_installed_apps()
    {
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, new[] { "edge" }, Slots(3, black: new[] { "word" }),
                                       notInstalled: new[] { "Spotify" });
        Assert.Equal(new[] { "vs code", "android studio" }, plan.Top!.Select(t => t.App));
    }

    [Fact]
    public void Open_app_is_never_predicted_and_the_next_one_is_chosen()
    {
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, new[] { "Edge" }, Slots(1));
        Assert.Equal("vs code", plan.TopPrediction);
        Assert.Equal(0.5, plan.TopProbability, 6);           // 0.20 / (1 - 0.60)
        Assert.Equal(new[] { "vs code" }, plan.Picks.Select(p => p.App));
    }

    [Fact]
    public void Open_app_is_matched_by_exe_or_alias_name()
    {
        // "msedge.exe" and "Code" are how Windows names them; the model says "edge" / "vs code".
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, new[] { "msedge.exe", "Code" }, Slots(2));
        Assert.DoesNotContain(plan.Picks, p => p.App is "edge" or "vs code");
        Assert.Equal("spotify", plan.TopPrediction);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(2)]
    [InlineData(3)]
    public void Preloads_exactly_the_number_the_user_set(int n)
    {
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, new[] { "edge" }, Slots(n));
        Assert.Equal(n, plan.Picks.Count);
        Assert.Equal(new[] { "vs code", "spotify", "android studio" }.Take(n), plan.Picks.Select(p => p.App));
    }

    [Fact]
    public void Count_is_clamped_to_one_to_five()
    {
        var labels = new[] { "a", "b", "c", "d", "e", "f", "g" };
        var even   = Enumerable.Repeat(1.0 / 7, 7).ToArray();
        Assert.Single(PreloadPlanner.Plan(labels, even, null, null, Array.Empty<string>(), Slots(0)).Picks);
        Assert.Equal(5, PreloadPlanner.Plan(labels, even, null, null, Array.Empty<string>(), Slots(9)).Picks.Count);
    }

    [Fact]
    public void Apps_the_model_rules_out_are_not_preloaded()
    {
        // android studio 7% and word 3% are under the 10% floor, so only 3 of 5 slots are used.
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, Array.Empty<string>(), Slots(5));
        Assert.Equal(new[] { "edge", "vs code", "spotify" }, plan.Picks.Select(p => p.App));
    }

    [Fact]
    public void Pinned_apps_come_first_and_blacklisted_never_load()
    {
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, new[] { "edge" },
                                       Slots(2, pinned: new[] { "Word" }, black: new[] { "VS Code" }));
        Assert.Equal(new[] { ("word", PickSource.Pinned), ("spotify", PickSource.Model) },
                     plan.Picks.Select(p => (p.App, p.Source)));
    }

    [Fact]
    public void Pinned_app_that_is_open_is_skipped()
    {
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, new[] { "spotify" }, Slots(1, pinned: new[] { "spotify" }));
        Assert.Equal("edge", plan.Picks.Single().App);
    }

    [Fact]
    public void Verifier_agreement_is_reported()
    {
        var plan = PreloadPlanner.Plan(Labels, Probs, Labels, new[] { 0.5, 0.3, 0.1, 0.05, 0.05 },
                                       new[] { "edge" }, Slots(2));
        Assert.True(plan.Agreed);
        Assert.Equal("vs code", plan.VerifierTop);
        Assert.DoesNotContain(plan.Picks, p => p.Source == PickSource.Verifier);
    }

    [Fact]
    public void Disagreeing_verifier_gets_the_last_slot_but_never_the_first()
    {
        var vProbs = new[] { 0.1, 0.1, 0.1, 0.65, 0.05 };   // network says android studio
        var two = PreloadPlanner.Plan(Labels, Probs, Labels, vProbs, new[] { "edge" }, Slots(2));
        Assert.False(two.Agreed);
        Assert.Equal(new[] { ("vs code", PickSource.Model), ("android studio", PickSource.Verifier) },
                     two.Picks.Select(p => (p.App, p.Source)));

        var one = PreloadPlanner.Plan(Labels, Probs, Labels, vProbs, new[] { "edge" }, Slots(1));
        Assert.Equal(new[] { "vs code" }, one.Picks.Select(p => p.App));
    }

    [Fact]
    public void Everything_open_means_no_prediction()
    {
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, Labels, Slots(3));
        Assert.Null(plan.TopPrediction);
        Assert.Empty(plan.Picks);
    }

    [Fact]
    public void Settings_file_parses_and_clamps()
    {
        var s = PreloadSettings.Parse("""
            {"max_preload_apps": 12, "app_preload_enabled": false, "pinned_apps": ["Spotify"],
             "blacklisted_apps": null, "min_confidence": 0.7, "unknown_key": 1}
            """);
        Assert.Equal(5, s.MaxPreloadApps);
        Assert.False(s.PreloadEnabled);
        Assert.Equal(new[] { "Spotify" }, s.PinnedApps);
        Assert.Empty(s.BlacklistedApps);
        Assert.Equal(0.7, s.NotifyConfidence);
        Assert.False(s.StrictMode);                 // default "smart"
        Assert.Equal(0.10, s.MinChance);            // default floor

        var t = PreloadSettings.Parse("""{"prediction_mode": "strict", "min_chance": 0.9}""");
        Assert.True(t.StrictMode);
        Assert.Equal(0.50, t.MinChance);            // clamped to the slider range
    }

    [Fact]
    public void Smart_mode_minimum_chance_drops_less_likely_apps()
    {
        // Edge open: vs code 50%, spotify 25%, android studio 17.5%, word 7.5%.
        var s = Slots(3); s.MinChance = 0.20;
        var plan = PreloadPlanner.Plan(Labels, Probs, null, null, new[] { "edge" }, s);
        Assert.Equal(new[] { "vs code", "spotify" }, plan.Picks.Select(p => p.App));
    }

    [Fact]
    public void Strict_mode_acts_only_at_the_confidence_bar()
    {
        var s = Slots(3); s.PredictionMode = "strict";          // bar 85%
        var none = PreloadPlanner.Plan(Labels, Probs, null, null, Array.Empty<string>(), s);
        Assert.Empty(none.Picks);                               // best is edge at 60%
        Assert.Equal("edge", none.TopPrediction);               // still shown on the inference screen

        var sure = PreloadPlanner.Plan(Labels, new[] { 0.90, 0.04, 0.03, 0.02, 0.01 }, null, null, Array.Empty<string>(), s);
        Assert.Equal(new[] { "edge" }, sure.Picks.Select(p => p.App));
    }

    [Fact]
    public void Settings_source_keeps_last_good_settings_when_file_breaks()
    {
        string path = Path.Combine(Path.GetTempPath(), $"zari_settings_{Guid.NewGuid():N}.json");
        try
        {
            File.WriteAllText(path, """{"max_preload_apps": 2}""");
            var src = new PreloadSettingsSource(path);
            Assert.Equal(2, src.Current.MaxPreloadApps);
            File.WriteAllText(path, "{ broken");
            File.SetLastWriteTimeUtc(path, DateTime.UtcNow.AddSeconds(5));
            Assert.Equal(2, src.Current.MaxPreloadApps);
        }
        finally { File.Delete(path); }
    }
}
