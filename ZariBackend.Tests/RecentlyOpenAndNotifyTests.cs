using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public class RecentlyOpenAndNotifyTests
{
    private static readonly DateTime T0 = new(2026, 11, 29, 10, 0, 0);

    [Fact]
    public void Closed_app_stays_excluded_for_ten_minutes()
    {
        var r = new RecentlyOpen();
        r.Update(new[] { "msedge" }, T0);                                   // Edge open
        Assert.Contains("edge", r.Update(Array.Empty<string>(), T0.AddMinutes(1)));   // just closed
        Assert.Contains("edge", r.Update(Array.Empty<string>(), T0.AddMinutes(10)));
        Assert.DoesNotContain("edge", r.Update(Array.Empty<string>(), T0.AddMinutes(11)));
    }

    [Fact]
    public void Just_closed_app_is_not_predicted_next()
    {
        var r = new RecentlyOpen();
        r.Update(new[] { "Edge" }, T0);
        var excluded = r.Update(Array.Empty<string>(), T0.AddMinutes(2));
        var plan = PreloadPlanner.Plan(new[] { "edge", "vs code", "spotify" }, new[] { 0.7, 0.2, 0.1 },
                                       null, null, excluded, new PreloadSettings { MaxPreloadApps = 1 });
        Assert.Equal("vs code", plan.TopPrediction);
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
