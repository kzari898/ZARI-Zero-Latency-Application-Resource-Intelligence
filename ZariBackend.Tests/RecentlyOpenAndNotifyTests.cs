using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public class RecentlyOpenAndNotifyTests
{
    private static readonly DateTime T0 = new(2026, 11, 29, 10, 0, 0);

    [Fact]
    public void Closed_app_counts_as_recent_for_thirty_minutes()
    {
        var r = new RecentlyOpen();
        r.Update(new[] { "msedge" }, T0);                                   // Edge open
        Assert.Contains("edge", r.Update(Array.Empty<string>(), T0.AddMinutes(1)));   // just closed
        Assert.Contains("edge", r.Update(Array.Empty<string>(), T0.AddMinutes(30)));
        Assert.DoesNotContain("edge", r.Update(Array.Empty<string>(), T0.AddMinutes(31)));
    }

    private static PreloadPlan PlanAfterClose(double edgeP, int minutesAfterClose)
    {
        var r = new RecentlyOpen();
        r.Update(new[] { "Edge" }, T0);
        var recent = r.Update(Array.Empty<string>(), T0.AddMinutes(minutesAfterClose));
        return PreloadPlanner.Plan(new[] { "edge", "vs code", "spotify" }, new[] { edgeP, (1 - edgeP) * 0.7, (1 - edgeP) * 0.3 },
                                   null, null, Array.Empty<string>(), new PreloadSettings { MaxPreloadApps = 1 },
                                   recentlyClosed: recent);
    }

    [Fact]
    public void Just_closed_app_under_85_percent_waits_thirty_minutes()
    {
        Assert.Equal("vs code", PlanAfterClose(0.70, 2).TopPrediction);
        Assert.Equal("vs code", PlanAfterClose(0.70, 29).TopPrediction);
        Assert.Equal("edge", PlanAfterClose(0.70, 31).TopPrediction);   // 30 min up: warmed (toast due too)
    }

    [Fact]
    public void Just_closed_app_at_85_percent_is_warmed_straight_away()
    {
        var plan = PlanAfterClose(0.90, 2);
        Assert.Equal("edge", plan.TopPrediction);
        Assert.Equal(new[] { "edge" }, plan.Picks.Select(p => p.App));
    }

    private static bool Notify(double p, DateTime now, DateTime? last, Dictionary<string, DateTime>? perApp = null) =>
        NotifyPolicy.ShouldNotify(new[] { ("spotify", p) }, 0.85, now, last, perApp ?? new());

    [Fact]
    public void First_prediction_notifies_at_any_confidence()
        => Assert.True(Notify(0.30, T0, null));

    [Fact]
    public void Lower_confidence_waits_thirty_minutes_after_any_toast()
    {
        Assert.False(Notify(0.60, T0.AddMinutes(29), T0));
        Assert.True(Notify(0.60, T0.AddMinutes(30), T0));
    }

    [Fact]
    public void Eighty_five_percent_skips_the_wait_but_not_for_the_same_app_twice()
    {
        Assert.True(Notify(0.90, T0.AddMinutes(1), T0));
        var perApp = new Dictionary<string, DateTime> { ["spotify"] = T0 };
        Assert.False(Notify(0.90, T0.AddMinutes(5), T0, perApp));
    }

    [Fact]
    public void High_confidence_app_waits_thirty_minutes_after_it_was_closed()
    {
        // Toast at 9:00 (T0 - 60 min), app used until T0 (last seen open = T0).
        var perApp = new Dictionary<string, DateTime> { ["spotify"] = T0 };
        Assert.False(Notify(0.90, T0.AddMinutes(10), T0.AddMinutes(-60), perApp));
        Assert.False(Notify(0.90, T0.AddMinutes(29), T0.AddMinutes(-60), perApp));
        Assert.True(Notify(0.90, T0.AddMinutes(30), T0.AddMinutes(-60), perApp));
    }

    [Fact]
    public void Lower_confidence_app_also_waits_thirty_minutes_after_it_was_closed()
    {
        var perApp = new Dictionary<string, DateTime> { ["spotify"] = T0 };
        Assert.False(Notify(0.60, T0.AddMinutes(20), T0.AddMinutes(-60), perApp));   // global gap is long over
        Assert.True(Notify(0.60, T0.AddMinutes(30), T0.AddMinutes(-60), perApp));
    }

    [Fact]
    public void Nothing_warm_means_no_toast()
        => Assert.False(NotifyPolicy.ShouldNotify(Array.Empty<(string, double)>(), 0.85, T0, null, new Dictionary<string, DateTime>()));
}
