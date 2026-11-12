using System.Text.Json.Nodes;
using Xunit;
using ZariBackend;

namespace ZariBackend.Tests;

public class MlpModelTests
{
    private static string Fixture => File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "Fixtures", "mlp_fixture.json"));

    [Fact]
    public void Loads_and_reproduces_reference_outputs()
    {
        var m = MlpModel.Parse(Fixture);   // Parse runs the parity check
        Assert.Equal(3, m.LayerCount);
        Assert.Equal(new[] { "edge", "vs code", "spotify" }, m.Labels);
        var p = m.PredictProba(new float[14]);   // the 14-feature vector is accepted; first 12 are used
        Assert.Equal(1.0, p.Sum(), 6);
    }

    [Fact]
    public void Rejects_a_file_whose_parity_does_not_match()
    {
        var doc = JsonNode.Parse(Fixture)!;
        var w = doc["layers"]![0]!["weights"]![0]!.AsArray();
        w[0] = w[0]!.GetValue<double>() + 0.5;
        Assert.Throws<InvalidDataException>(() => MlpModel.Parse(doc.ToJsonString()));
    }

    [Fact]
    public void Rejects_file_without_parity_or_with_wrong_shapes()
    {
        var noParity = JsonNode.Parse(Fixture)!;
        noParity["parity"] = new JsonArray();
        Assert.Throws<InvalidDataException>(() => MlpModel.Parse(noParity.ToJsonString()));

        var badLabels = JsonNode.Parse(Fixture)!;
        badLabels["labels"]!.AsArray().Add("extra");
        Assert.Throws<InvalidDataException>(() => MlpModel.Parse(badLabels.ToJsonString()));
    }
}

public class ModelHealthTests
{
    private static readonly DateTime T0 = new(2026, 11, 12, 9, 0, 0);

    /// <summary>Forest always predicts spotify, network always predicts vs code; user opens <paramref name="opened"/>.</summary>
    private static void Rounds(ModelHealth h, int n, Func<int, string> opened)
    {
        for (int i = 0; i < n; i++)
        {
            var at = T0.AddMinutes(20 * i);
            h.OnPrediction(ModelHealth.Forest, "spotify", "edge", at);
            h.OnPrediction(ModelHealth.Network, "vs code", "edge", at);
            h.Observe(opened(i), at.AddMinutes(2));
            h.Observe("edge", at.AddMinutes(11));   // closes anything still open as a miss
        }
    }

    [Fact]
    public void Scores_each_model_on_its_own_predictions()
    {
        var h = new ModelHealth(persist: false, window: TimeSpan.FromMinutes(10));
        Rounds(h, 10, i => i < 7 ? "Spotify" : "Code");
        Assert.Equal(new ModelStats("forest", 7, 10), h.Stats(ModelHealth.Forest));
        Assert.Equal(new ModelStats("network", 3, 10), h.Stats(ModelHealth.Network));
    }

    [Fact]
    public void Stays_on_forest_until_enough_evidence()
    {
        var h = new ModelHealth(persist: false, window: TimeSpan.FromMinutes(10));
        Rounds(h, ModelHealth.MinScored - 1, _ => "vs code");     // network much better, but too few outcomes
        Assert.False(h.UpdatePrimary(true, true));
        Assert.Equal(ModelHealth.Forest, h.Primary);
    }

    [Fact]
    public void Switches_to_network_when_forest_is_clearly_worse_and_back_when_it_recovers()
    {
        var h = new ModelHealth(persist: false, window: TimeSpan.FromMinutes(10));
        Rounds(h, 40, i => i % 4 == 0 ? "spotify" : "vs code");   // forest 25%, network 75%
        Assert.True(h.UpdatePrimary(true, true));
        Assert.Equal(ModelHealth.Network, h.Primary);

        Rounds(h, 200, _ => "spotify");                          // forest now always right
        Assert.True(h.UpdatePrimary(true, true));
        Assert.Equal(ModelHealth.Forest, h.Primary);
    }

    [Fact]
    public void Network_takes_over_when_forest_is_missing()
    {
        var h = new ModelHealth(persist: false);
        Assert.True(h.UpdatePrimary(forestAvailable: false, networkAvailable: true));
        Assert.Equal(ModelHealth.Network, h.Primary);
        Assert.True(h.UpdatePrimary(forestAvailable: true, networkAvailable: true));
        Assert.Equal(ModelHealth.Forest, h.Primary);
    }

    [Fact]
    public void History_survives_a_restart()
    {
        string path = Path.Combine(Path.GetTempPath(), $"zari_health_{Guid.NewGuid():N}.json");
        try
        {
            var a = new ModelHealth(path, TimeSpan.FromMinutes(10));
            Rounds(a, 5, _ => "spotify");
            var b = new ModelHealth(path, TimeSpan.FromMinutes(10));
            Assert.Equal(new ModelStats("forest", 5, 5), b.Stats(ModelHealth.Forest));
        }
        finally { File.Delete(path); }
    }
}
