using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public class SettingsAndProbesTests
{
    [Fact]
    public void Flutter_settings_carry_safety_schedules_triggers_and_gaming()
    {
        var s = PreloadSettings.Parse("""
            {"temp_threshold_c": 55, "battery_threshold_pct": 25, "ram_threshold_pct": 70, "green_mode": true,
             "schedules": [{"day": 3, "start_minute": 1260, "end_minute": 1270, "enabled": true}],
             "trigger_unlock": false, "gaming_keep_screen_on": false}
            """);
        Assert.Equal(55, s.TempThresholdC);
        Assert.Equal(25, s.BatteryThresholdPct);
        Assert.Equal(70, s.RamThresholdPct);
        Assert.True(s.GreenMode);
        Assert.Single(s.Schedules!);
        Assert.False(s.TriggerUnlock);
        Assert.True(s.TriggerBoot);                 // missing key keeps the default
        Assert.False(s.GamingKeepScreenOn);
        Assert.True(s.GamingSnoozeNotifications);
    }

    [Fact]
    public void Defaults_when_flutter_has_not_written_them()
    {
        var s = PreloadSettings.Parse("{}");
        Assert.Equal(75, s.TempThresholdC);          // spec 40 °C raised to 75 °C
        Assert.Equal(20, s.BatteryThresholdPct);
        Assert.Equal(80, s.RamThresholdPct);         // predictions stop at 80% RAM
        Assert.Null(s.GreenMode);                   // engine keeps its own value
        Assert.Null(s.Schedules);                    // engine keeps its own table
        Assert.Equal(15, s.GreenIntervalSeconds);
        Assert.Equal(300, PreloadSettings.Parse("{\"green_interval_s\": 999}").GreenIntervalSeconds);
    }

    [Theory]
    [InlineData(2026, 11, 29, 23, 0, true)]    // Sunday 23:00 – inside Sunday 22:00-07:00
    [InlineData(2026, 11, 30, 6, 59, true)]    // Monday 06:59 – the overnight tail
    [InlineData(2026, 11, 30, 7, 0, false)]    // end is exclusive
    [InlineData(2026, 11, 29, 3, 0, false)]    // Sunday 03:00 belongs to Saturday's night, not this rule
    [InlineData(2026, 11, 30, 23, 0, false)]   // Monday 23:00 – different day
    public void Overnight_rule_runs_into_the_next_day(int y, int mo, int d, int h, int mi, bool blocked)
    {
        var rule = new ScheduleRule { Day = 7, StartMinute = 22 * 60, EndMinute = 7 * 60 };
        Assert.Equal(blocked, rule.Blocks(new DateTime(y, mo, d, h, mi, 0)));
    }

    [Theory]
    [InlineData(2026, 11, 11, 21, 0, true)]    // Wednesday 21:00 – inside 21:00-21:10
    [InlineData(2026, 11, 11, 21, 9, true)]
    [InlineData(2026, 11, 11, 21, 10, false)]  // end is exclusive
    [InlineData(2026, 11, 12, 21, 5, false)]   // Thursday
    public void Schedule_rule_blocks_only_its_window(int y, int mo, int d, int h, int mi, bool blocked)
    {
        var rule = new ScheduleRule { Day = 3, StartMinute = 21 * 60, EndMinute = 21 * 60 + 10 };
        Assert.Equal(blocked, rule.Blocks(new DateTime(y, mo, d, h, mi, 0)));
        Assert.False(new ScheduleRule { Day = 3, StartMinute = 0, EndMinute = 1440, Enabled = false }
            .Blocks(new DateTime(2026, 11, 11, 12, 0, 0)));
    }

    [Theory]
    [InlineData("ok 33.68 73.05", "available", 33.68, 73.05)]
    [InlineData("disabled", "disabled", null, null)]
    [InlineData("nodata Initializing", "no data", null, null)]
    [InlineData("garbage", "error", null, null)]
    public void Location_output_is_parsed(string output, string status, double? lat, double? lon)
    {
        var r = LocationProbe.Parse(output, DateTime.Now);
        Assert.Equal(status, r.Status);
        Assert.Equal(lat, r.Latitude);
        Assert.Equal(lon, r.Longitude);
    }

    [Theory]
    [InlineData("Headphones (WH-1000XM4 Stereo)", true)]
    [InlineData("Speakers (Realtek(R) Audio)", false)]
    [InlineData("Headset Earphone (AirPods)", true)]
    public void Headphone_names_are_recognised(string name, bool headphones) =>
        Assert.Equal(headphones, new AudioDevice("id", name).LooksLikeHeadphones);
}
