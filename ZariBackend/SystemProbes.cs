// ============================================================
//  SystemProbes.cs
//  Real device signals for the Context Awareness Service (Module 3):
//    - AudioEndpoint: the default audio output device (Core Audio /
//      MMDevice API). A change of device is the "headphones plugged /
//      unplugged" trigger (spec FR3.3). Replaces the old check, which
//      called headphones "connected" whenever audiodg.exe was running
//      (i.e. always).
//    - LocationProbe: network-based position from the Windows Location
//      Service (System.Device.Location → Windows Location API), which
//      honours the user's privacy setting (spec FR3.2). Coordinates are
//      rounded to ~1 km and never leave the PC.
// ============================================================

using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace ZariBackend
{
    public sealed record AudioDevice(string Id, string Name)
    {
        private static readonly string[] HeadphoneWords =
            { "headphone", "headset", "earphone", "earbud", "buds", "airpods", "hands-free", "handsfree", "bluetooth" };

        public bool LooksLikeHeadphones =>
            HeadphoneWords.Any(w => Name.Contains(w, StringComparison.OrdinalIgnoreCase));
    }

    public static class AudioEndpoint
    {
        [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] private class MMDeviceEnumeratorCom { }

        [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDeviceEnumerator
        {
            [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
            [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice endpoint);
        }

        [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IMMDevice
        {
            [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, out IntPtr iface);
            [PreserveSig] int OpenPropertyStore(int access, out IntPtr store);
            [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
        }

        private const int eRender = 0, eMultimedia = 1;
        private const string FriendlyNameKey  = "{a45c254e-df1c-4efd-8020-67d146a850e0},14";  // PKEY_Device_FriendlyName
        private const string DeviceDescKey    = "{a45c254e-df1c-4efd-8020-67d146a850e0},2";   // PKEY_Device_DeviceDesc ("Speakers")
        private const string InterfaceNameKey = "{b3f8fa53-0004-438e-9003-51a46e139bfc},6";   // PKEY_DeviceInterface_FriendlyName

        /// <summary>The current default playback device, or null when there is none / the API is unavailable.</summary>
        public static AudioDevice? Current()
        {
            try
            {
                var en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
                try
                {
                    if (en.GetDefaultAudioEndpoint(eRender, eMultimedia, out var dev) != 0 || dev == null) return null;
                    try
                    {
                        if (dev.GetId(out var id) != 0 || string.IsNullOrEmpty(id)) return null;
                        return new AudioDevice(id, FriendlyName(id) ?? id);
                    }
                    finally { Marshal.ReleaseComObject(dev); }
                }
                finally { Marshal.ReleaseComObject(en); }
            }
            catch { return null; }
        }

        /// <summary>Device name from the MMDevices registry key ("Speakers (Realtek(R) Audio)").</summary>
        private static string? FriendlyName(string id)
        {
            try
            {
                string guid = id[(id.LastIndexOf('.') + 1)..];          // {0.0.0.00000000}.{guid}
                using var k = Registry.LocalMachine.OpenSubKey(
                    $@"SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render\{guid}\Properties");
                if (k == null) return null;
                // Windows keeps the name in two parts: "Speakers" + "Realtek(R) Audio".
                string? kind = k.GetValue(DeviceDescKey) as string;
                string? iface = k.GetValue(InterfaceNameKey) as string;
                if (kind != null && iface != null) return $"{kind} ({iface})";
                return kind ?? iface ?? k.GetValue(FriendlyNameKey) as string;
            }
            catch { return null; }
        }
    }

    public sealed record LocationReading(string Status, double? Latitude, double? Longitude, DateTime At);

    public static class LocationProbe
    {
        /// <summary>
        /// Asks the Windows Location Service for a position (up to ~8 s).
        /// Status: "available", "disabled" (privacy setting / service off), "no data" or "error".
        /// </summary>
        public static async Task<LocationReading> ReadAsync()
        {
            const string script =
                "Add-Type -AssemblyName System.Device; " +
                "$w = New-Object System.Device.Location.GeoCoordinateWatcher; " +
                "$null = $w.TryStart($false, [TimeSpan]::FromSeconds(6)); " +
                "Start-Sleep -Milliseconds 1500; " +
                "if ($w.Permission -eq 'Denied') { 'disabled' } " +
                "elseif ($w.Position.Location.IsUnknown) { 'nodata ' + $w.Status } " +
                "else { 'ok ' + [Math]::Round($w.Position.Location.Latitude, 2) + ' ' + [Math]::Round($w.Position.Location.Longitude, 2) }; " +
                "$w.Stop()";
            try
            {
                var psi = new ProcessStartInfo("powershell.exe", $"-NoProfile -NonInteractive -Command \"{script}\"")
                {
                    UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true,
                };
                using var p = Process.Start(psi)!;
                using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(15));
                string output = (await p.StandardOutput.ReadToEndAsync(cts.Token)).Trim();
                await p.WaitForExitAsync(cts.Token);
                return Parse(output, DateTime.Now);
            }
            catch { return new LocationReading("error", null, null, DateTime.Now); }
        }

        internal static LocationReading Parse(string output, DateTime at)
        {
            var parts = output.Split(' ', StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length == 3 && parts[0] == "ok" &&
                double.TryParse(parts[1], System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var lat) &&
                double.TryParse(parts[2], System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out var lon))
                return new LocationReading("available", lat, lon, at);
            if (output.StartsWith("disabled")) return new LocationReading("disabled", null, null, at);
            if (output.StartsWith("nodata")) return new LocationReading("no data", null, null, at);
            return new LocationReading("error", null, null, at);
        }
    }
}
