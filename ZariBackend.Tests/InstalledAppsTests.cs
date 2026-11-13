using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public sealed class InstalledAppsTests : IDisposable
{
    private readonly string _dir = Path.Combine(Path.GetTempPath(), $"zari_inst_{Guid.NewGuid():N}");
    private static readonly DateTime T0 = new(2026, 11, 12, 10, 0, 0);

    public InstalledAppsTests() => Directory.CreateDirectory(_dir);
    public void Dispose() { try { Directory.Delete(_dir, true); } catch { } }

    private string FakeExe(string name)
    {
        string p = Path.Combine(_dir, name + ".exe");
        File.WriteAllText(p, "MZ");
        return p;
    }

    private (InstalledApps, AppLocator) New() =>
        (new InstalledApps(Path.Combine(_dir, "installed_apps.json")), new AppLocator(Path.Combine(_dir, "app_paths.json")));

    [Fact]
    public void App_found_then_removed_is_marked_uninstalled_and_reported_once()
    {
        var (inv, loc) = New();
        string exe = FakeExe("zzqtool");
        var labels = new[] { "zzq tool" };

        var first = inv.Apply(new() { new InstalledApp { Name = "zzq tool", Exe = exe } }, labels, loc, T0);
        Assert.Equal(LabelStatus.Installed, inv.Labels["zzq tool"].Status);
        Assert.Empty(first.NewlyUninstalledLabels);
        Assert.Empty(first.Added);                      // first scan never reports everything as "new"

        File.Delete(exe);
        var second = inv.Apply(new(), labels, loc, T0.AddMinutes(10));
        Assert.Equal(LabelStatus.Uninstalled, inv.Labels["zzq tool"].Status);
        Assert.Equal(new[] { "zzq tool" }, second.NewlyUninstalledLabels);
        Assert.Equal(new[] { "zzq tool" }, second.Removed);
        Assert.Contains("zzq tool", inv.Uninstalled);
        Assert.Contains("zzq tool", inv.Unavailable);

        var third = inv.Apply(new(), labels, loc, T0.AddMinutes(20));
        Assert.Empty(third.NewlyUninstalledLabels);     // a retrain is triggered only once
        Assert.Equal(T0.AddMinutes(10), inv.Labels["zzq tool"].Since);
    }

    [Fact]
    public void Never_seen_label_is_not_found_not_uninstalled()
    {
        var (inv, loc) = New();
        inv.Apply(new(), new[] { "zzq helper webhost" }, loc, T0);
        Assert.Equal(LabelStatus.NotFound, inv.Labels["zzq helper webhost"].Status);
        Assert.DoesNotContain("zzq helper webhost", inv.Uninstalled);   // its training data is kept
        Assert.Contains("zzq helper webhost", inv.Unavailable);         // but it is not predicted
    }

    [Fact]
    public void Reinstall_makes_it_available_again_and_new_installs_are_listed()
    {
        var (inv, loc) = New();
        inv.Apply(new() { new InstalledApp { Name = "zzq paint" } }, new[] { "zzq paint" }, loc, T0);
        inv.Apply(new(), new[] { "zzq paint" }, loc, T0.AddMinutes(10));
        Assert.Equal(LabelStatus.Uninstalled, inv.Labels["zzq paint"].Status);

        var r = inv.Apply(new() { new InstalledApp { Name = "zzq paint" }, new InstalledApp { Name = "zzq new game" } },
                          new[] { "zzq paint" }, loc, T0.AddMinutes(20));
        Assert.Equal(LabelStatus.Installed, inv.Labels["zzq paint"].Status);
        Assert.Contains("zzq new game", r.Added);
        Assert.DoesNotContain("zzq paint", inv.Unavailable);
    }

    [Fact]
    public void Inventory_teaches_the_locator_where_apps_live()
    {
        var (inv, loc) = New();
        string exe = FakeExe("studio64zzq");
        inv.Apply(new() { new InstalledApp { Name = "ZZQ Studio", Exe = exe } }, new[] { "zzq studio" }, loc, T0);
        Assert.Equal(exe, loc.Resolve("zzq studio"));
        Assert.Equal(exe, inv.Labels["zzq studio"].Exe);
    }

    [Fact]
    public void State_survives_restart()
    {
        var (inv, loc) = New();
        inv.Apply(new() { new InstalledApp { Name = "zzq chat" } }, new[] { "zzq chat" }, loc, T0);
        inv.Apply(new(), new[] { "zzq chat" }, loc, T0.AddMinutes(10));
        var again = new InstalledApps(Path.Combine(_dir, "installed_apps.json"));
        Assert.Equal(LabelStatus.Uninstalled, again.Labels["zzq chat"].Status);
        Assert.Single(again.Changes, c => c.App == "zzq chat" && c.Change == "uninstalled" && c.At == T0.AddMinutes(10));
    }

    [Fact]
    public void Planner_never_picks_an_app_that_is_not_installed()
    {
        var plan = PreloadPlanner.Plan(new[] { "edge", "spotify", "vs code" }, new[] { 0.5, 0.3, 0.2 }, null, null,
                                       new[] { "edge" }, new PreloadSettings { MaxPreloadApps = 2 },
                                       notInstalled: new[] { "spotify" });
        Assert.Equal(new[] { "vs code" }, plan.Picks.Select(p => p.App));
    }
}

public class HeavyAppPrelauncherTests
{
    private static readonly DateTime Now = new(2026, 11, 12, 10, 0, 0);
    private static readonly PreloadPick Studio = new("android studio", 0.9, PickSource.Model);
    private const long Ram = 10L * 1024 * 1024 * 1024;

    [Fact]
    public void Prelaunches_only_when_every_rule_passes()
    {
        Assert.Null(HeavyAppPrelauncher.WhyNot(true, Studio, @"D:\AS\bin\studio64.exe", true, Ram, 0.85, false, null, Now));
    }

    [Theory]
    [InlineData(false, 0.90, true, 10L, false, "pre-launch is off in Settings")]
    [InlineData(true, 0.80, true, 10L, false, "80% < 85%")]
    [InlineData(true, 0.90, false, 10L, false, "not a heavy (JVM) app")]
    [InlineData(true, 0.90, true, 4L, false, "only 4.0 GB RAM free")]
    [InlineData(true, 0.90, true, 10L, true, "already running")]
    public void Refuses_with_a_reason(bool enabled, double p, bool jvm, long ramGb, bool running, string reason)
    {
        var pick = Studio with { Probability = p };
        Assert.Equal(reason, HeavyAppPrelauncher.WhyNot(enabled, pick, @"D:\AS\bin\studio64.exe", jvm,
                                                        ramGb * 1024 * 1024 * 1024, 0.85, running, null, Now));
    }

    [Fact]
    public void Respects_user_confidence_cooldown_and_pick_source()
    {
        Assert.Equal("90% < 95%", HeavyAppPrelauncher.WhyNot(true, Studio, "x.exe", true, Ram, 0.95, false, null, Now));
        Assert.Equal("pre-launched recently",
            HeavyAppPrelauncher.WhyNot(true, Studio, "x.exe", true, Ram, 0.85, false, Now.AddMinutes(-10), Now));
        Assert.Equal("not the model's own pick",
            HeavyAppPrelauncher.WhyNot(true, Studio with { Source = PickSource.Verifier }, "x.exe", true, Ram, 0.85, false, null, Now));
        Assert.Null(HeavyAppPrelauncher.WhyNot(true, Studio with { Source = PickSource.Pinned }, "x.exe", true, Ram, 0.85, false, null, Now));
    }

    [Fact]
    public void Jvm_ide_layout_is_detected()
    {
        string root = Path.Combine(Path.GetTempPath(), $"zari_ide_{Guid.NewGuid():N}");
        try
        {
            Directory.CreateDirectory(Path.Combine(root, "bin"));
            Directory.CreateDirectory(Path.Combine(root, "jbr"));
            Directory.CreateDirectory(Path.Combine(root, "lib"));
            Directory.CreateDirectory(Path.Combine(root, "plugins", "android"));
            File.WriteAllText(Path.Combine(root, "bin", "studio64.exe"), "MZ");
            File.WriteAllText(Path.Combine(root, "lib", "app.jar"), new string('x', 300));
            File.WriteAllText(Path.Combine(root, "lib", "util.jar"), "x");
            File.WriteAllText(Path.Combine(root, "plugins", "android", "android.jar"), "x");
            string exe = Path.Combine(root, "bin", "studio64.exe");

            Assert.Equal(root, AppWarmer.JvmIdeRoot(exe));
            var order = AppWarmer.JvmIdeFiles(exe, root).Select(Path.GetFileName).ToList();
            Assert.Equal(new[] { "studio64.exe", "app.jar", "util.jar", "android.jar" }, order);   // big core jar first
        }
        finally { Directory.Delete(root, true); }
    }
}
