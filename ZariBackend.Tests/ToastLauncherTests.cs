using System.Xml.Linq;
using ZariBackend;
using Xunit;

public class ToastLauncherTests
{
    private static List<XElement> Actions(string xml) =>
        XDocument.Parse(xml).Descendants("action").ToList();

    [Fact]
    public void Single_app_toast_opens_the_app_on_tap_and_button()
    {
        string xml = ToastLauncher.BuildXml(new[] { new ToastApp("edge", 0.91, 212) }, "Random Forest", "DNN", true);
        var toast = XDocument.Parse(xml).Root!;
        Assert.Equal("protocol", (string?)toast.Attribute("activationType"));
        Assert.Equal("zari:open?apps=edge", (string?)toast.Attribute("launch"));
        var a = Assert.Single(Actions(xml));
        Assert.Equal("Open Edge", (string?)a.Attribute("content"));
        Assert.Contains("91%", xml);
        Assert.Contains("212 MB", xml);
        Assert.Contains("DNN verifier (agreed)", xml);
    }

    [Fact]
    public void Multi_app_toast_asks_open_all_or_one_by_name()
    {
        var apps = new[] { new ToastApp("edge", 0.6, 100), new ToastApp("vs code", 0.3, 50) };
        string xml = ToastLauncher.BuildXml(apps, "Random Forest", null, false);
        Assert.Null(XDocument.Parse(xml).Root!.Attribute("launch"));      // body tap does not guess
        var acts = Actions(xml);
        Assert.Equal(new[] { "Open all (2)", "Edge", "Vs Code" }, acts.Select(a => (string?)a.Attribute("content")));
        Assert.Equal("zari:open?apps=edge,vs%20code", (string?)acts[0].Attribute("arguments"));
        Assert.Equal(new[] { "edge", "vs code" }, ToastLauncher.ParseApps((string)acts[0].Attribute("arguments")!));
    }

    [Fact]
    public void Five_apps_fit_the_toast_button_limit()
    {
        var apps = Enumerable.Range(1, 5).Select(i => new ToastApp($"app{i}", 0.2, 1)).ToList();
        var acts = Actions(ToastLauncher.BuildXml(apps, "Random Forest", null, false));
        Assert.Equal(ToastLauncher.MaxButtons, acts.Count);
        Assert.Equal(5, ToastLauncher.ParseApps((string)acts[0].Attribute("arguments")!).Count);
    }

    [Fact]
    public void Text_is_xml_escaped()
    {
        string xml = ToastLauncher.BuildXml(new[] { new ToastApp("a&b <x>", 0.9, 1) }, "M", null, false);
        XDocument.Parse(xml);   // throws if not escaped
    }

    [Fact]
    public void Links_open_only_apps_zari_offered()
    {
        string dir = Path.Combine(Path.GetTempPath(), $"zari_toast_{Guid.NewGuid():N}");
        Directory.CreateDirectory(dir);
        try
        {
            string exe = Path.Combine(dir, "edge.exe");
            File.WriteAllText(exe, "MZ");
            string offers = Path.Combine(dir, "offers.json");
            ToastLauncher.RememberOffers(new[] { ("Edge", exe), ("gone", Path.Combine(dir, "missing.exe")) }, offers);

            Assert.Equal(new[] { exe }, ToastLauncher.Resolve("zari:open?apps=edge,cmd,gone", offers));
            Assert.Equal(new[] { exe }, ToastLauncher.Resolve("\"zari:open?apps=edge/\"", offers));
            Assert.Empty(ToastLauncher.Resolve("zari:run?apps=edge", offers));
            Assert.Empty(ToastLauncher.Resolve("https://evil/?apps=edge", offers));
        }
        finally { Directory.Delete(dir, true); }
    }
}
