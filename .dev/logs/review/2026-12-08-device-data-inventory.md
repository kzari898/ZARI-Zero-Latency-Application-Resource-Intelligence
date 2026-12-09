---
title: Inventory of all device data collected and how
status: done
created: 2026-12-08
updated: 2026-12-08
area: review
---
## Request
List every piece of data ZARI takes from the device (RAM, CPU, temperature, etc.) and the API / logic used for each.

## Actions
Read only (no code changed):
- ZariBackend/BackgroundDataCollector.cs, SystemProbes.cs, ContextAwarenessService.cs, EnergyMonitor.cs, ResourceSafetyGuard.cs, InstalledApps.cs (header), CloudSyncManager.cs (header), Program.cs (lines 340-470)
- windows/runner/flutter_window.cpp (getRamMetrics, getCpuTemperature)
- lib/services/system_monitor.dart, context_collector_service.dart, firebase_service.dart (grep + partial read)
- Grep for DllImport / Registry / PerformanceCounter / SetWinEventHook / GetLastInputInfo across ZariBackend

## Outcome
Answered in chat with a table per data item (source API, file, frequency, where stored).
Key finding: CPU temperature is NOT a sensor reading anywhere. C# engine estimates 35 + load x 0.35 (GetSystemTimes);
Flutter native fallback estimates 31 + load x 0.18. Comments in BackgroundDataCollector.cs header and system_monitor.dart
still say "WMI MSAcpi_ThermalZoneTemperature" / "real sensor" — those comments are wrong.
Header comment also says Bluetooth/battery/RAM use PowerShell WMI; actually battery + RAM use kernel32 P/Invoke,
Bluetooth uses PowerShell Get-PnpDevice.

Follow-up question (same day): how the watchdog / heartbeat run. Read scripts/ZARI_Watchdog.vbs,
scripts/install_background_collector.ps1 (task settings), scripts/windows-installer/Install.ps1,
Program.cs heartbeat + engine_status.json, lib/services/engine_status_service.dart (isLive < 60 s).
Three layers: Startup-folder VBS watchdog (every 3 min, WMI Win32_Process + .heartbeat age > 8 min -> taskkill + restart),
scheduled task ZARI_BackgroundCollector (AtLogOn, repeat 3 min, restart on fail 999x/1 min, IgnoreNew),
single-instance mutex Local\ZARI_Engine. Heartbeat written every engine tick (3 s / 15 s Green) and by the collector every 3 min.

## Follow-ups
- Either fix the misleading comments or add a real temperature source (WMI MSAcpi_ThermalZoneTemperature needs admin and is often missing; LibreHardwareMonitor is the usual option).
- Report/defence text should say "estimated CPU temperature".
