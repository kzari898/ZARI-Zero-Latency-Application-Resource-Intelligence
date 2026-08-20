# Z.A.R.I. Data Collector — Friends Package

**Zero-latency Application Resource Intelligence**

This package collects system telemetry data (WiFi, Bluetooth, Battery, RAM, and running apps) every 1 minute in the background. It works silently — no window, no interaction needed.

---

## Requirements

- Windows 10/11 (64-bit)
- **No .NET SDK or installation required** — the collector is fully self-contained.

---

## ⚡ 1-Click Quick Setup

1. **Extract the `package.zip` folder.**
2. **Double-click `INSTALL.bat` (or `START_HERE.bat`).**

**That's it! Everything happens automatically:**
- Installs to `C:\ZARI` (or local app data).
- Starts logging telemetry immediately.
- Auto-starts silently whenever Windows boots/logs in.
- Auto-recovers within 3 minutes if terminated.
- Telemetry CSV is saved to `Documents\ZARI_Data\context_snapshots.csv`.

---

## 🛠️ Helpful 1-Click Utilities

| File | Purpose |
|------|---------|
| `INSTALL.bat` | 1-Click install and background service startup |
| `CHECK_STATUS.bat` | 1-Click check to see if collector and watchdog are actively running |
| `VIEW_DATA.bat` | 1-Click to open the `ZARI_Data` folder and view `context_snapshots.csv` |
| `UNINSTALL.bat` | 1-Click to stop all processes and clean up startup entries (keeps collected data safe) |

---

## What Data is Collected?

Every 1 minute, one row is added to the CSV with:

| Column | Example | Description |
|--------|---------|-------------|
| `captured_at` | `2026-08-14T15:30:00` | ISO 8601 Timestamp |
| `hour_of_day` | `15` | Hour (0-23) |
| `day_of_week` | `6` | Day index |
| `wifi_connected` | `1` | 1 if WiFi is connected, 0 otherwise |
| `wifi_ssid` | `HomeWifi` | Connected WiFi network name |
| `bluetooth_enabled` | `1` | 1 if Bluetooth is on, 0 otherwise |
| `bluetooth_device_count` | `2` | Number of paired/connected devices |
| `battery_percent` | `85.0` | Current battery level |
| `is_charging` | `1` | 1 if charging / on AC power |
| `ram_usage_percent` | `67.50` | Total system RAM utilization % |
| `foreground_apps` | `Edge\|Chrome\|WhatsApp\|Discord` | Active foreground application names |

---

## Troubleshooting & Manual Commands (Optional)

If you prefer using PowerShell directly:

```powershell
# Manual Install
Set-ExecutionPolicy -Scope Process Bypass
.\install.ps1

# Manual Uninstall
Set-ExecutionPolicy -Scope Process Bypass
.\uninstall.ps1

# Check Status
Get-Process -Name ZariBackend -ErrorAction SilentlyContinue
```
