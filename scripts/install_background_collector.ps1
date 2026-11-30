# ==============================================================
#  install_background_collector.ps1
#  Registers ZariBackend.exe as a Windows Scheduled Task that:
#    1. Starts at every user logon
#    2. Repeats every 3 minutes indefinitely (auto-restart if killed)
#    3. Runs hidden — no console window
#  NO ADMIN rights needed.
#
#  HOW TO RUN (regular PowerShell, no admin):
#    Set-ExecutionPolicy -Scope Process Bypass
#    .\scripts\install_background_collector.ps1
# ==============================================================

param(
    [string]$ExePath = ""   # leave blank to auto-detect
)

$TaskName = "ZARI_BackgroundCollector"

# 1. Auto-detect ZariBackend.exe
if ([string]::IsNullOrWhiteSpace($ExePath)) {
    $ScriptDir   = Split-Path -Parent $MyInvocation.MyCommand.Definition
    $ProjectRoot = Split-Path -Parent $ScriptDir

    $Candidates = @(
        Join-Path $ProjectRoot "ZariBackend\bin\Release\net9.0-windows\win-x64\publish\ZariBackend.exe"
        Join-Path $ProjectRoot "ZariBackend\bin\Release\net9.0-windows\win-x64\ZariBackend.exe"
        Join-Path $ProjectRoot "ZariBackend\bin\Release\net9.0-windows\ZariBackend.exe"
        Join-Path $ProjectRoot "ZariBackend\bin\Debug\net9.0-windows\win-x64\ZariBackend.exe"
    )

    foreach ($c in $Candidates) {
        if (Test-Path $c) { $ExePath = (Resolve-Path $c).Path; break }
    }
}

if ([string]::IsNullOrWhiteSpace($ExePath) -or -not (Test-Path $ExePath)) {
    Write-Host ""
    Write-Host "  ERROR: ZariBackend.exe not found." -ForegroundColor Red
    Write-Host ""
    Write-Host "  Build it first:" -ForegroundColor Yellow
    Write-Host "    dotnet publish ZariBackend\ZariBackend.csproj -c Release"
    Write-Host ""
    exit 1
}

Write-Host ""
Write-Host "  Z.A.R.I. Background Collector - Installer" -ForegroundColor Cyan
Write-Host "  ===========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "  EXE : $ExePath" -ForegroundColor Green

$WorkDir = Split-Path -Parent $ExePath

# 2. Remove old task / shortcut if exists
$existingTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
if ($existingTask) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    Write-Host "  Removed old scheduled task."
}
# Also remove legacy startup shortcut if it exists
$StartupFolder = [System.Environment]::GetFolderPath('Startup')
$OldShortcut   = Join-Path $StartupFolder "ZARI_BackgroundCollector.lnk"
if (Test-Path $OldShortcut) {
    Remove-Item $OldShortcut -Force
    Write-Host "  Removed legacy startup shortcut."
}

# 2b. Deploy heartbeat-aware watchdog VBS to Startup folder
#     Kill any running old watchdog first
Get-Process -Name wscript -ErrorAction SilentlyContinue | ForEach-Object {
    $cmdLine = (Get-CimInstance Win32_Process -Filter "ProcessID = $($_.Id)" -ErrorAction SilentlyContinue).CommandLine
    if ($cmdLine -like "*ZARI_Watchdog*") {
        Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
        Write-Host "  Killed old watchdog (PID $($_.Id))"
    }
}
$WatchdogSrc  = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Definition) "ZARI_Watchdog.vbs"
$WatchdogDest = Join-Path $StartupFolder "ZARI_Watchdog.vbs"
if (Test-Path $WatchdogSrc) {
    $vbsContent = (Get-Content $WatchdogSrc -Raw).Replace("ZARI_EXE_PATH_PLACEHOLDER", $ExePath)
    Set-Content -Path $WatchdogDest -Value $vbsContent -Encoding ASCII
    Write-Host "  [OK] Deployed watchdog to Startup folder" -ForegroundColor Green
} else {
    Write-Host "  WARN: ZARI_Watchdog.vbs not found at $WatchdogSrc" -ForegroundColor Yellow
}

# 3. Create Scheduled Task with two triggers:
#    A) AtLogOn — starts when user logs in
#    B) Repetition — every 3 minutes, indefinitely (auto-restarts if killed)
$Action  = New-ScheduledTaskAction -Execute $ExePath -WorkingDirectory $WorkDir
# -User: a logon trigger for "any user" needs admin (Access is denied otherwise)
$Trigger = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
# Set 3-minute repetition indefinitely
$Trigger.Repetition = (New-ScheduledTaskTrigger -Once -At "00:00" `
    -RepetitionInterval (New-TimeSpan -Minutes 3)).Repetition

$Settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -ExecutionTimeLimit (New-TimeSpan -Days 0) `
    -RestartCount 999 `
    -RestartInterval (New-TimeSpan -Minutes 1) `
    -MultipleInstances IgnoreNew

# Hidden = true means no visible window
$Principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited

Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $Action `
    -Trigger $Trigger `
    -Settings $Settings `
    -Principal $Principal `
    -Description "ZARI Background Data Collector - collects system telemetry every 3 min for ML training" `
    | Out-Null

Write-Host ""
Write-Host "  [OK] Scheduled Task '$TaskName' created!" -ForegroundColor Green
Write-Host ""
Write-Host "  From now on, every Windows login will:" -ForegroundColor White
Write-Host "    1. Start ZariBackend.exe automatically (hidden)"
Write-Host "    2. If the process dies, it restarts within 3 minutes"
Write-Host "    3. Collects WiFi, Bluetooth, RAM, processes every 3 minutes"
Write-Host "    4. Appends rows to:"
$DocsPath = [System.Environment]::GetFolderPath('MyDocuments')
Write-Host "       $DocsPath\ZARI_Data\context_snapshots.csv" -ForegroundColor Cyan
Write-Host ""

# 4. Start right now (non-interactive — always start)
Start-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
Write-Host ""
Write-Host "  [OK] Collector is running!" -ForegroundColor Green

# Also start the watchdog immediately
if (Test-Path $WatchdogDest) {
    Start-Process "wscript.exe" -ArgumentList "`"$WatchdogDest`"" -WindowStyle Hidden
    Write-Host "  [OK] Watchdog is running!" -ForegroundColor Green
}

Write-Host "  Check for data at:" -ForegroundColor DarkGray
Write-Host "  $DocsPath\ZARI_Data\context_snapshots.csv" -ForegroundColor DarkGray

Write-Host ""
Write-Host "  To uninstall: .\scripts\uninstall_background_collector.ps1" -ForegroundColor Yellow
Write-Host ""
