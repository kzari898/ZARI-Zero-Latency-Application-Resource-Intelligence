# ==============================================================
#  ZARI Data Collector - Install Script (Friends Package)
# ==============================================================

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Definition

# Locate ZariBackend.exe
$ExeSource = Join-Path $ScriptDir "bin\ZariBackend.exe"
if (-not (Test-Path $ExeSource)) {
    $ExeSource = Join-Path $ScriptDir "ZariBackend.exe"
}

Write-Host ""
Write-Host "  ============================================" -ForegroundColor Cyan
Write-Host "    Z.A.R.I. Data Collector - Installing...   " -ForegroundColor Cyan
Write-Host "  ============================================" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-Path $ExeSource)) {
    Write-Host "  [ERROR] ZariBackend.exe not found!" -ForegroundColor Red
    Write-Host "  Please ensure the zip package was properly extracted." -ForegroundColor Yellow
    exit 1
}

$BinDir = Split-Path -Parent $ExeSource

# 1. Determine destination directory with graceful fallback
$PrimaryDir  = "C:\ZARI"
$FallbackDir = Join-Path $env:LOCALAPPDATA "ZARI"
$InstallDir  = $PrimaryDir

try {
    if (-not (Test-Path $PrimaryDir)) {
        New-Item -ItemType Directory -Path $PrimaryDir -Force -ErrorAction Stop | Out-Null
    }
    # Test write permissions
    $testFile = Join-Path $PrimaryDir ".perm_test"
    [System.IO.File]::WriteAllText($testFile, "ok")
    if (Test-Path $testFile) { Remove-Item $testFile -Force }
} catch {
    $InstallDir = $FallbackDir
    if (-not (Test-Path $InstallDir)) {
        New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    }
}

# Stop old instance before copying files to prevent file locking
Get-Process -Name "ZariBackend" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

# Copy files
Copy-Item "$BinDir\*" $InstallDir -Recurse -Force
$ExePath = Join-Path $InstallDir "ZariBackend.exe"
Write-Host "  [OK] Installed to: $InstallDir" -ForegroundColor Green

# 2. Create ZARI_Data folder in Documents
$DocsPath = [System.Environment]::GetFolderPath('MyDocuments')
$DataDir  = Join-Path $DocsPath "ZARI_Data"
if (-not (Test-Path $DataDir)) { 
    New-Item -ItemType Directory -Path $DataDir -Force | Out-Null 
}
Write-Host "  [OK] Data storage ready: $DataDir" -ForegroundColor Green

# 3. Create startup shortcut
$StartupFolder = [System.Environment]::GetFolderPath('Startup')
$ShortcutPath  = Join-Path $StartupFolder "ZARI_BackgroundCollector.lnk"
if (Test-Path $ShortcutPath) { Remove-Item $ShortcutPath -Force }

$WshShell = New-Object -ComObject WScript.Shell
$Shortcut = $WshShell.CreateShortcut($ShortcutPath)
$Shortcut.TargetPath       = $ExePath
$Shortcut.WorkingDirectory = $InstallDir
$Shortcut.WindowStyle      = 7
$Shortcut.Description      = "ZARI Background Data Collector"
$Shortcut.Save()
Write-Host "  [OK] Auto-start on Windows login configured" -ForegroundColor Green

# 4. Create watchdog script in Startup
$escapedExePath = $ExePath.Replace('\', '\\')
$watchdogContent = @"
Dim exePath
exePath = "$ExePath"
Dim shell, fso
Set shell = CreateObject("WScript.Shell")
Set fso   = CreateObject("Scripting.FileSystemObject")
If Not fso.FileExists(exePath) Then WScript.Quit
Dim workDir
workDir = fso.GetParentFolderName(exePath)
Do While True
    Dim running : running = False
    Dim objWMI, colProcs
    Set objWMI = GetObject("winmgmts:\\.\root\cimv2")
    Set colProcs = objWMI.ExecQuery("SELECT Name FROM Win32_Process WHERE Name = 'ZariBackend.exe'")
    If colProcs.Count > 0 Then running = True
    Set colProcs = Nothing : Set objWMI = Nothing
    If Not running Then 
        shell.CurrentDirectory = workDir
        shell.Run Chr(34) & exePath & Chr(34), 0, False
    End If
    WScript.Sleep 180000
Loop
"@
$watchdogPath = Join-Path $StartupFolder "ZARI_Watchdog.vbs"
Set-Content -Path $watchdogPath -Value $watchdogContent -Force
Write-Host "  [OK] Watchdog installed (auto-restarts every 3 min)" -ForegroundColor Green

# 5. Start background processes immediately
Start-Process -FilePath $ExePath -WorkingDirectory $InstallDir -WindowStyle Minimized
Start-Process -FilePath "wscript.exe" -ArgumentList "`"$watchdogPath`""
Write-Host "  [OK] Background collector started successfully!" -ForegroundColor Green

Write-Host ""
Write-Host "  ============================================" -ForegroundColor Green
Write-Host "    SETUP COMPLETE - RUNNING IN BACKGROUND    " -ForegroundColor Green
Write-Host "  ============================================" -ForegroundColor Green
Write-Host "  Telemetry is logged every 1 minute to:" -ForegroundColor White
Write-Host "  $DataDir\context_snapshots.csv" -ForegroundColor Cyan
Write-Host ""
Write-Host "  - Automatically runs when computer starts" -ForegroundColor DarkGray
Write-Host "  - No user interaction needed" -ForegroundColor DarkGray
Write-Host "  - Check status anytime with CHECK_STATUS.bat" -ForegroundColor DarkGray
Write-Host ""
