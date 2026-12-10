using System.Text.Json;
using System.Text.Json.Nodes;
using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public class ForestModelTests
{
    private static readonly string FixturePath =
        Path.Combine(AppContext.BaseDirectory, "Fixtures", "forest_fixture.json");

    private static string Fixture => File.ReadAllText(FixturePath);

    [Fact]
    public void Loads_fixture_and_matches_sklearn_probabilities()
    {
        var model = ForestModel.Parse(Fixture);   // Parse itself enforces parity
        Assert.Equal(14, model.FeatureCount);
        Assert.True(model.TreeCount > 0);

        var parity = JsonNode.Parse(Fixture)!["parity"]!.AsArray();
        foreach (var row in parity)
        {
            var x = row!["x"]!.AsArray().Select(v => v!.GetValue<float>()).ToArray();
            var expected = row["proba"]!.AsArray().Select(v => v!.GetValue<double>()).ToArray();
            var got = model.PredictProba(x);
            for (int i = 0; i < got.Length; i++) Assert.Equal(expected[i], got[i], 1e-5);
            Assert.Equal(1.0, got.Sum(), 1e-5);
        }
    }

    [Fact]
    public void Learned_habits_list_the_expected_app_for_each_time_of_day()
    {
        var model = ForestModel.Parse(Fixture);
        var doc = LearnedHabits.Build(model, new RawContext(), "none", "none");
        var cells = doc["cells"]!.AsArray();
        Assert.Equal(12, cells.Count);                                  // 2 days x 6 times
        Assert.Equal(model.Labels.Count, doc["apps"]!.AsArray().Count);
        foreach (var c in cells)
        {
            var top = c!["top"]!.AsArray();
            Assert.Contains(top[0]!["app"]!.GetValue<string>(), model.Labels);
            Assert.True(top[0]!["p"]!.GetValue<double>() >= top[^1]!["p"]!.GetValue<double>());
        }
    }

    [Fact]
    public void Rejects_file_whose_parity_rows_do_not_match()
    {
        var doc = JsonNode.Parse(Fixture)!;
        var proba = doc["parity"]![0]!["proba"]!.AsArray();
        proba[0] = proba[0]!.GetValue<double>() + 0.2;
        var ex = Assert.Throws<InvalidDataException>(() => ForestModel.Parse(doc.ToJsonString()));
        Assert.Contains("Parity", ex.Message);
    }

    [Fact]
    public void Rejects_file_without_parity_rows()
    {
        var doc = JsonNode.Parse(Fixture)!;
        doc["parity"] = new JsonArray();
        Assert.Throws<InvalidDataException>(() => ForestModel.Parse(doc.ToJsonString()));
    }

    [Fact]
    public void Rejects_unknown_format()
    {
        var doc = JsonNode.Parse(Fixture)!;
        doc["format"] = "something-else";
        Assert.Throws<InvalidDataException>(() => ForestModel.Parse(doc.ToJsonString()));
    }

    [Fact]
    public void Rejects_tree_with_cycle()
    {
        var doc = JsonNode.Parse(Fixture)!;
        var tree = doc["trees"]![0]!;
        tree["left"]![0] = 0;   // root points to itself -> would loop forever
        Assert.Throws<InvalidDataException>(() => ForestModel.Parse(doc.ToJsonString()));
    }

    [Fact]
    public void Wrong_feature_count_throws()
    {
        var model = ForestModel.Parse(Fixture);
        Assert.Throws<ArgumentException>(() => model.PredictProba(new float[12]));
    }

    [Fact]
    public void FeatureVector_matches_python_build_features()
    {
        var checks = JsonNode.Parse(Fixture)!["feature_checks"]!.AsArray();
        Assert.NotEmpty(checks);
        for (int r = 0; r < checks.Count; r++)
        {
            var raw = checks[r]!["raw"]!;
            bool second = r == 1;   // second row: missing Wi-Fi signal and CPU in the source data
            var ctx = new RawContext
            {
                Timestamp            = DateTime.Parse(raw["captured_at"]!.GetValue<string>()),
                WifiConnected        = raw["wifi_connected"]!.GetValue<int>() == 1,
                WifiSignalDbm        = second ? null : raw["wifi_signal_dbm"]!.GetValue<double>(),
                BluetoothEnabled     = raw["bluetooth_enabled"]!.GetValue<int>() == 1,
                BluetoothDeviceCount = raw["bluetooth_device_count"]!.GetValue<int>(),
                BatteryPercent       = raw["battery_percent"]!.GetValue<double>(),
                IsCharging           = raw["is_charging"]!.GetValue<int>() == 1,
                CpuTemperatureC      = second ? null : raw["cpu_temperature_c"]!.GetValue<double>(),
                RamUsagePercent      = raw["ram_usage_percent"]!.GetValue<double>(),
                ForegroundAppCount   = raw["foreground_app_count"]!.GetValue<int>(),
            };
            var expected = checks[r]!["expected"]!.AsArray().Select(v => v!.GetValue<float>()).ToArray();
            var got = FeatureVector.Build(ctx);
            Assert.Equal(expected.Length, got.Length);
            for (int i = 0; i < got.Length; i++)
                Assert.True(Math.Abs(expected[i] - got[i]) < 1e-6, $"row {r} feature {i}: python {expected[i]} vs C# {got[i]}");
        }
    }
}
