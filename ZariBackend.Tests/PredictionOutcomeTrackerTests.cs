using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public class PredictionOutcomeTrackerTests
{
    private static readonly DateTime T0 = new(2026, 11, 11, 9, 0, 0);

    [Fact]
    public void Hit_when_predicted_app_comes_to_foreground_within_window()
    {
        var t = new PredictionOutcomeTracker(TimeSpan.FromMinutes(10));
        Assert.Equal(Outcome.Pending, t.OnPrediction("p1", "chrome", "vs code", T0));
        Assert.Empty(t.Observe("vs code", T0.AddMinutes(2)));
        var r = t.Observe("Chrome", T0.AddMinutes(4));
        Assert.Equal(new[] { ("p1", Outcome.Hit) }, r);
        Assert.Equal(0, t.OpenCount);
    }

    [Fact]
    public void Miss_when_window_expires()
    {
        var t = new PredictionOutcomeTracker(TimeSpan.FromMinutes(10));
        t.OnPrediction("p1", "spotify", "vs code", T0);
        Assert.Empty(t.Observe("vs code", T0.AddMinutes(9)));
        Assert.Equal(new[] { ("p1", Outcome.Miss) }, t.Observe("spotify", T0.AddMinutes(11)));
    }

    [Fact]
    public void App_already_in_front_is_not_scored()
    {
        var t = new PredictionOutcomeTracker();
        Assert.Equal(Outcome.NotScored, t.OnPrediction("p1", "vs code", "Code.exe", T0));
        Assert.Equal(0, t.OpenCount);
    }

    [Fact]
    public void Repeat_prediction_while_one_is_open_is_not_scored()
    {
        var t = new PredictionOutcomeTracker();
        Assert.Equal(Outcome.Pending, t.OnPrediction("p1", "chrome", "vs code", T0));
        Assert.Equal(Outcome.NotScored, t.OnPrediction("p2", "chrome", "vs code", T0.AddSeconds(10)));
        Assert.Equal(1, t.OpenCount);
    }

    [Theory]
    [InlineData("Code.exe", "vs code")]
    [InlineData("VS Code", "vs code")]
    [InlineData("msedge", "edge")]
    [InlineData("  Chrome ", "chrome")]
    [InlineData(null, "")]
    public void AppName_normalizes_like_training_labels(string? input, string expected) =>
        Assert.Equal(expected, AppName.Normalize(input));

    [Fact]
    public void Prediction_restored_after_restart_is_still_scored()
    {
        var t = new PredictionOutcomeTracker(TimeSpan.FromMinutes(10));
        t.Restore("p1", "Spotify", T0);                 // saved by the previous engine run
        t.Restore("p1", "Spotify", T0);                 // restoring twice keeps one
        Assert.Equal(1, t.OpenCount);
        Assert.Equal(new[] { ("p1", Outcome.Hit) }, t.Observe("spotify", T0.AddMinutes(3)));
    }
}
