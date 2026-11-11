# ==============================================================
#  reset_zari_data.ps1
#  Safely resets ZARI database and CSV telemetry to start fresh.
#  Automatically creates a timestamped backup before wiping.
#
#  HOW TO RUN:
#    powershell.exe -ExecutionPolicy Bypass -File .\scripts\reset_zari_data.ps1
# ==============================================================

Write-Host ""
Write-Host "  ============================================" -ForegroundColor Cyan
Write-Host "         Z.A.R.I. Database Reset Utility      " -ForegroundColor Cyan
Write-Host "  ============================================" -ForegroundColor Cyan
Write-Host ""

$DocsFolder = [System.Environment]::GetFolderPath('MyDocuments')
$DataDir    = Join-Path $DocsFolder "ZARI_Data"

if (-not (Test-Path $DataDir)) {
    Write-Host "  [INFO] No ZARI_Data folder found. Already fresh!" -ForegroundColor Green
    exit 0
}

# 1. Stop background service to release database lock
Write-Host "  [1/4] Stopping active background processes..." -ForegroundColor Yellow
Stop-Process -Name "ZariBackend" -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500

# 2. Create safety backup
$TimeStamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
$BackupDir = Join-Path $DocsFolder "ZARI_Data_Backup_$TimeStamp"

Write-Host "  [2/4] Creating safety backup at:" -ForegroundColor Yellow
Write-Host "        $BackupDir" -ForegroundColor DarkGray
New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
Copy-Item -Path "$DataDir\*" -Destination $BackupDir -Recurse -Force

# 3. Clean files
Write-Host "  [3/4] Resetting database and CSV logs..." -ForegroundColor Yellow

$FilesToRemove = @(
    "zari.db", "zari.db-shm", "zari.db-wal",
    "context_snapshots.csv", "behavioral_logs.csv",
    "zari_collector_diagnostics.log", ".heartbeat"
)

foreach ($f in $FilesToRemove) {
    $target = Join-Path $DataDir $f
    if (Test-Path $target) {
        Remove-Item -Path $target -Force -ErrorAction SilentlyContinue
    }
}

# 4. Restart clean background collector
Write-Host "  [4/4] Restarting clean ZARI background engine..." -ForegroundColor Yellow
if (Test-Path "C:\ZARI\ZariBackend.exe") {
    Start-Process "C:\ZARI\ZariBackend.exe" -WindowStyle Hidden
}

Write-Host ""
Write-Host "  [SUCCESS] ZARI database has been completely reset!" -ForegroundColor Green
Write-Host "  A new, fresh database and CSV will be generated automatically." -ForegroundColor Green
Write-Host "  (Your previous data is safely archived in: $BackupDir)" -ForegroundColor DarkGray
Write-Host ""
