// ============================================================
//  ToastLauncher.cs
//  "Apps pre-warmed" notifications that open the app on a tap.
//
//  - One app:  tapping the toast (or its button) opens the app.
//  - 2+ apps:  the toast asks: "Open all (N)" or one button per app name.
//  Buttons use a per-user URI scheme (zari:open?apps=edge,whatsapp) that
//  Windows hands to "ZariBackend.exe --open <uri>" (WinExe: no console).
//  Security: the handler only opens apps ZARI itself offered in a toast
//  (Documents\ZARI_Data\toast_offers.json, label -> exe), so a web page
//  calling zari: links cannot start arbitrary programs.
// ============================================================

using System.Diagnostics;
using System.Globalization;
using System.Security;
using System.Text;
using System.Text.Json;
using Microsoft.Win32;

namespace ZariBackend
{
    /// <summary>One app in a toast: label, chance it is next, MB staged in the file cache.</summary>
    public sealed record ToastApp(string App, double Probability, double CachedMb);

    public static class ToastLauncher
    {
        public const string Scheme = "zari";
        public const string Aumid = "Z.A.R.I.";
        public const int MaxButtons = 5;   // Windows toast limit

        private static string DataDir => Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ZARI_Data");
        public static string OffersPath => Path.Combine(DataDir, "toast_offers.json");

        public static string Display(string label) =>
            CultureInfo.InvariantCulture.TextInfo.ToTitleCase(label);

        public static string OpenUri(IEnumerable<string> apps) =>
            $"{Scheme}:open?apps={string.Join(",", apps.Select(a => Uri.EscapeDataString(AppName.Normalize(a))))}";

        /// <summary>App labels in a zari:open?apps=... link; empty for anything else.</summary>
        public static List<string> ParseApps(string uri)
        {
            const string prefix = Scheme + ":open?apps=";
            uri = uri.Trim().Trim('"').TrimEnd('/');
            if (!uri.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) return new();
            return uri[prefix.Length..].Split(',', StringSplitOptions.RemoveEmptyEntries)
                      .Select(a => AppName.Normalize(Uri.UnescapeDataString(a)))
                      .Where(a => a.Length > 0).Distinct().ToList();
        }

        /// <summary>Toast XML (pure; unit-tested).</summary>
        public static string BuildXml(IReadOnlyList<ToastApp> apps, string model, string? verifier, bool agreed)
        {
            static string E(string s) => SecurityElement.Escape(s) ?? "";
            string modelLine = verifier == null ? $"{model} model"
                : $"{model} + {verifier} verifier ({(agreed ? "agreed" : "split decision")})";
            double mb = apps.Sum(a => a.CachedMb);
            string cache = mb > 0 ? $"{mb:F0} MB of binaries staged in the Windows file cache" : "binaries resident in the Windows file cache";
            var sb = new StringBuilder();

            if (apps.Count == 1)
            {
                var a = apps[0];
                string uri = OpenUri(new[] { a.App });
                sb.Append($"<toast activationType=\"protocol\" launch=\"{E(uri)}\"><visual><binding template=\"ToastGeneric\">");
                sb.Append($"<text>Z.A.R.I. · {E(Display(a.App))} pre-warmed</text>");
                sb.Append($"<text>P(next app) = {a.Probability:P0} · {E(modelLine)}</text>");
                sb.Append($"<text>{E(cache)}: cold-start disk I/O removed. Tap to launch.</text>");
                sb.Append("</binding></visual><actions>");
                sb.Append($"<action content=\"Open {E(Display(a.App))}\" activationType=\"protocol\" arguments=\"{E(uri)}\"/>");
            }
            else
            {
                string list = string.Join(" · ", apps.Select(a => $"{Display(a.App)} {a.Probability:P0}"));
                // No launch attribute: tapping the body only dismisses, the buttons are the choice.
                sb.Append("<toast><visual><binding template=\"ToastGeneric\">");
                sb.Append($"<text>Z.A.R.I. · {apps.Count} apps pre-warmed (top-{apps.Count} slots)</text>");
                sb.Append($"<text>{E(list)} · {E(modelLine)}</text>");
                sb.Append($"<text>{E(cache)}. Open all, or pick one:</text>");
                sb.Append("</binding></visual><actions>");
                sb.Append($"<action content=\"Open all ({apps.Count})\" activationType=\"protocol\" arguments=\"{E(OpenUri(apps.Select(a => a.App)))}\"/>");
                // shortcut: with 5 slots only the top 4 get a name button (toast limit 5), "Open all" still opens all 5.
                foreach (var a in apps.Take(MaxButtons - 1))
                    sb.Append($"<action content=\"{E(Display(a.App))}\" activationType=\"protocol\" arguments=\"{E(OpenUri(new[] { a.App }))}\"/>");
            }
            sb.Append("</actions></toast>");
            return sb.ToString();
        }

        /// <summary>Shows a toast through Windows PowerShell's WinRT bridge (no extra dependencies).</summary>
        public static void Show(string xml)
        {
            string script =
                "[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null\n" +
                "[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null\n" +
                "$x = New-Object Windows.Data.Xml.Dom.XmlDocument\n" +
                $"$x.LoadXml(@'\n{xml}\n'@)\n" +
                $"[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{Aumid}').Show([Windows.UI.Notifications.ToastNotification]::new($x))\n";
            var psi = new ProcessStartInfo("powershell.exe",
                "-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand " +
                Convert.ToBase64String(Encoding.Unicode.GetBytes(script)))
            { CreateNoWindow = true, UseShellExecute = false };
            Process.Start(psi)?.Dispose();
        }

        /// <summary>Remembers which executable each offered app runs (the handler opens nothing else).</summary>
        public static void RememberOffers(IEnumerable<(string App, string Exe)> offers, string? path = null)
        {
            path ??= OffersPath;
            var map = ReadOffers(path);
            foreach (var (app, exe) in offers) map[AppName.Normalize(app)] = exe;
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            File.WriteAllText(path + ".tmp", JsonSerializer.Serialize(map));
            File.Move(path + ".tmp", path, overwrite: true);
        }

        private static Dictionary<string, string> ReadOffers(string path)
        {
            try
            {
                if (File.Exists(path))
                    return JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(path)) ?? new();
            }
            catch { }
            return new();
        }

        /// <summary>Executables to start for a zari: link: offered apps only, files that still exist.</summary>
        public static List<string> Resolve(string uri, string? path = null)
        {
            var offers = ReadOffers(path ?? OffersPath);
            return ParseApps(uri).Where(offers.ContainsKey).Select(a => offers[a]).Where(File.Exists).ToList();
        }

        /// <summary>"--open zari:..." handler. Returns how many apps were started.</summary>
        public static int Open(string uri)
        {
            int started = 0;
            foreach (var exe in Resolve(uri))
            {
                try { LaunchBenchmark.StartApp(exe); started++; }
                catch (Exception ex) { Console.WriteLine($"[Toast] could not start {exe}: {ex.Message}"); }
            }
            return started;
        }

        /// <summary>Registers zari: links and the toast sender name for this user (HKCU, no admin needed).</summary>
        public static void Register(string engineExe)
        {
            try
            {
                using (var k = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{Scheme}"))
                {
                    k.SetValue("", "URL:Z.A.R.I. app launcher");
                    k.SetValue("URL Protocol", "");
                }
                using (var cmd = Registry.CurrentUser.CreateSubKey($@"Software\Classes\{Scheme}\shell\open\command"))
                    cmd.SetValue("", $"\"{engineExe}\" --open \"%1\"");
                using (var id = Registry.CurrentUser.CreateSubKey($@"Software\Classes\AppUserModelId\{Aumid}"))
                    id.SetValue("DisplayName", "Z.A.R.I.");
            }
            catch (Exception ex) { Console.WriteLine($"[Toast] could not register {Scheme}: links: {ex.Message}"); }
        }
    }
}
