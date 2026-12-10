using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

// Same sequence as scripts/tests/test_switch_history.py: the live state before each switch
// must equal the prev_app / prev_app_2 the training rows get for that switch.
public class SwitchHistoryTests
{
    private static readonly HashSet<string> Known = new() { "edge", "vs code", "spotify" };
    private static readonly DateTime T0 = new(2026, 12, 10, 9, 0, 0);

    [Fact]
    public void Tracks_the_last_two_known_apps_and_resets_after_a_gap()
    {
        var h = new SwitchHistory();
        Assert.Equal((SwitchHistory.None, SwitchHistory.None), (h.Prev1, h.Prev2));
        h.Observe("edge", T0, Known.Contains);
        h.Observe("file explorer", T0.AddMinutes(1), Known.Contains);   // not a forest app: ignored
        h.Observe("vs code", T0.AddMinutes(2), Known.Contains);
        h.Observe("vs code", T0.AddMinutes(3), Known.Contains);         // same app: not a switch
        Assert.Equal(("vs code", "edge"), (h.Prev1, h.Prev2));          // training row for the switch to spotify
        h.Observe("spotify", T0.AddMinutes(4), Known.Contains);
        Assert.Equal(("spotify", "vs code"), (h.Prev1, h.Prev2));
        h.Observe("edge", T0.AddMinutes(19), Known.Contains);            // 15 min gap: new session
        Assert.Equal(("edge", SwitchHistory.None), (h.Prev1, h.Prev2));
    }

    [Fact]
    public void Features_are_context_then_last_app_then_the_one_before()
    {
        var ctx = new RawContext { Timestamp = T0 };
        var labels = new[] { "edge", "spotify", "vs code" };
        var f = FeatureVector.BuildWithHistory(ctx, labels, "vs code", "edge");
        Assert.Equal(FeatureVector.Length + 6, f.Length);
        Assert.Equal(FeatureVector.Build(ctx), f[..FeatureVector.Length]);
        Assert.Equal(new float[] { 0, 0, 1, 1, 0, 0 }, f[FeatureVector.Length..]);
        Assert.All(FeatureVector.BuildWithHistory(ctx, labels, "none", "none")[FeatureVector.Length..], v => Assert.Equal(0, v));
    }
}
