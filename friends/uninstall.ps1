# ==============================================================
#  ZARI Data Collector - Uninstall Script (Friends Package)
# ==============================================================

$InstallDirPrimary  = "C:\ZARI"
$InstallDirFallback = Join-Path $env:LOCALAPPDATA "ZARI"
$StartupFolder      = [System.Environment]::GetFolderPath('Startup')

Write-Host ""
Write-Host "  ============================================" -ForegroundColor Cyan
Write-Host "    Z.A.R.I. Data Collector - Uninstalling... " -ForegroundColor Cyan
Write-Host "  ============================================" -ForegroundColor Cyan
Write-Host ""

# 1. Stop background processes
Get-Process -Name "ZariBackend" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Get-Process -Name "wscript" -ErrorAction SilentlyContinue | Where-Object {
    try { 
        (Get-CimInstance Win32_Process -Filter "ProcessId = $($_.Id)").CommandLine -like "*ZARI*" 
    } catch { $false }
} | Stop-Process -Force -ErrorAction SilentlyContinue

Write-Host "  [OK] Background processes terminated" -ForegroundColor Green

# 2. Remove startup shortcut
$shortcut = Join-Path $StartupFolder "ZARI_BackgroundCollector.lnk"
if (Test-Path $shortcut) { 
    Remove-Item $shortcut -Force 
    Write-Host "  [OK] Removed startup shortcut" -ForegroundColor Green
}

# 3. Remove watchdog
$watchdog = Join-Path $StartupFolder "ZARI_Watchdog.vbs"
if (Test-Path $watchdog) { 
    Remove-Item $watchdog -Force 
    Write-Host "  [OK] Removed watchdog script" -ForegroundColor Green
}

# 4. Remove install directories
if (Test-Path $InstallDirPrimary) { 
    Remove-Item $InstallDirPrimary -Recurse -Force -ErrorAction SilentlyContinue 
    Write-Host "  [OK] Removed primary installation folder" -ForegroundColor Green
}
if (Test-Path $InstallDirFallback) { 
    Remove-Item $InstallDirFallback -Recurse -Force -ErrorAction SilentlyContinue 
    Write-Host "  [OK] Removed fallback installation folder" -ForegroundColor Green
}

Write-Host ""
$DocsPath = [System.Environment]::GetFolderPath('MyDocuments')
$DataFile = Join-Path $DocsPath "ZARI_Data\context_snapshots.csv"

Write-Host "  [SUCCESS] Uninstalled successfully!" -ForegroundColor Green
Write-Host "  Note: Your collected data was preserved at:" -ForegroundColor White
Write-Host "  $DataFile" -ForegroundColor DarkGray
Write-Host ""
