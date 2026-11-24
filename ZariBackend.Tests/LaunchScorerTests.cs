using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public class LaunchScorerTests
{
    [Fact]
    public void First_call_reports_nothing_even_with_apps_open()
    {
        var s = new LaunchScorer();
        Assert.Empty(s.NewlyOpened(new[] { "Edge", "Spotify" }));   // engine start: those were already open
    }

    [Fact]
    public void Launch_of_a_ready_app_is_a_hit_and_of_another_app_a_miss()
    {
        var s = new LaunchScorer();
        s.NewlyOpened(new[] { "edge" });
        s.SetPicks(new[] { "vs code", "spotify" });
        var opened = s.NewlyOpened(new[] { "edge", "Code.exe" });
        Assert.Equal(new[] { "vs code" }, opened);
        Assert.True(s.WasReady(opened[0]));
        Assert.False(s.WasReady("powerpoint"));
    }

    [Fact]
    public void Switching_between_open_apps_is_not_a_launch()
    {
        var s = new LaunchScorer();
        s.NewlyOpened(new[] { "edge", "spotify" });
        Assert.Empty(s.NewlyOpened(new[] { "spotify", "edge" }));
    }

    [Fact]
    public void Closing_and_reopening_counts_as_a_new_launch()
    {
        var s = new LaunchScorer();
        s.NewlyOpened(new[] { "edge", "spotify" });
        s.NewlyOpened(new[] { "edge" });
        Assert.Equal(new[] { "spotify" }, s.NewlyOpened(new[] { "edge", "Spotify" }));
    }

    [Fact]
    public void Reset_skips_apps_opened_while_paused()
    {
        var s = new LaunchScorer();
        s.NewlyOpened(new[] { "edge" });
        s.SetPicks(new[] { "spotify" });
        s.Reset();
        Assert.Empty(s.NewlyOpened(new[] { "edge", "spotify" }));
        Assert.False(s.WasReady("spotify"));
    }

    [Theory]
    [InlineData("Code.exe", "vs code")]
    [InlineData("VS Code", "vs code")]
    [InlineData("msedge", "edge")]
    [InlineData("  Chrome ", "chrome")]
    [InlineData(null, "")]
    public void AppName_normalizes_like_training_labels(string? input, string expected) =>
        Assert.Equal(expected, AppName.Normalize(input));
}
