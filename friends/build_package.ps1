# ==============================================================
#  friends/build_package.ps1
#  Run this on YOUR machine to build a self-contained package
#  that can be copied to any Windows laptop.
#
#  HOW TO RUN:
#    Set-ExecutionPolicy -Scope Process Bypass
#    .\friends\build_package.ps1
#
#  OUTPUT: 
#    friends\package\      (unzipped directory)
#    friends\package.zip   (ready to send to friends!)
# ==============================================================

$ErrorActionPreference = "Stop"

$ScriptDir   = Split-Path -Parent $MyInvocation.MyCommand.Definition
$ProjectRoot = Split-Path -Parent $ScriptDir
$CsprojPath  = Join-Path $ProjectRoot "ZariBackend\ZariBackend.csproj"
$PackageDir  = Join-Path $ScriptDir "package"
$ZipPath     = Join-Path $ScriptDir "package.zip"

Write-Host ""
Write-Host "  ================================================" -ForegroundColor Cyan
Write-Host "      Z.A.R.I. Friends Package Builder (1-Click)  " -ForegroundColor Cyan
Write-Host "  ================================================" -ForegroundColor Cyan
Write-Host ""

# 1. Check dotnet SDK
if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    Write-Host "  [ERROR] .NET SDK not found. Install from https://dot.net/download" -ForegroundColor Red
    exit 1
}

# 2. Clean old package contents safely
if (-not (Test-Path $PackageDir)) {
    New-Item -ItemType Directory -Path $PackageDir -Force | Out-Null
} else {
    try {
        Get-ChildItem -Path $PackageDir -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    } catch {
        # Continue if minor handle lock
    }
}

# 3. Publish self-contained single-file exe
Write-Host "  [1/4] Publishing self-contained ZariBackend.exe (win-x64)..." -ForegroundColor Yellow

dotnet publish $CsprojPath `
    -c Release `
    -r win-x64 `
    --self-contained true `
    -p:PublishSingleFile=true `
    -p:IncludeNativeLibrariesForSelfExtract=true `
    -o (Join-Path $PackageDir "bin")

if ($LASTEXITCODE -ne 0) {
    Write-Host "  [ERROR] Build failed!" -ForegroundColor Red
    exit 1
}

# 4. Copy 1-Click Launchers and Scripts
Write-Host "  [2/4] Copying 1-Click batch launchers and scripts..." -ForegroundColor Yellow

$filesToCopy = @(
    "INSTALL.bat",
    "START_HERE.bat",
    "UNINSTALL.bat",
    "CHECK_STATUS.bat",
    "VIEW_DATA.bat",
    "install.ps1",
    "uninstall.ps1",
    "README.md"
)

foreach ($file in $filesToCopy) {
    $src = Join-Path $ScriptDir $file
    if (Test-Path $src) {
        Copy-Item $src $PackageDir -Force
    } else {
        Write-Host "  [WARNING] File missing from friends dir: $file" -ForegroundColor Yellow
    }
}

# 5. Compress into package.zip
Write-Host "  [3/4] Creating zip distribution archive: package.zip..." -ForegroundColor Yellow
if (Test-Path $ZipPath) {
    Remove-Item $ZipPath -Force -ErrorAction SilentlyContinue
}

Compress-Archive -Path "$PackageDir\*" -DestinationPath $ZipPath -Force

Write-Host "  [4/4] Package built and compressed successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "  ================================================" -ForegroundColor Green
Write-Host "                    BUILD SUMMARY                 " -ForegroundColor Green
Write-Host "  ================================================" -ForegroundColor Green
Write-Host "  Folder: $PackageDir" -ForegroundColor White
$zipSize = "{0:N2} MB" -f ((Get-Item $ZipPath).Length / 1MB)
Write-Host "  Zip:    $ZipPath ($zipSize)" -ForegroundColor Cyan
Write-Host ""
Write-Host "  How friends use it:" -ForegroundColor Yellow
Write-Host "    1. Send 'package.zip' to your friend." -ForegroundColor White
Write-Host "    2. Friend extracts the zip." -ForegroundColor White
Write-Host "    3. Friend simply double-clicks: 'INSTALL.bat' or 'START_HERE.bat'" -ForegroundColor Green
Write-Host "       (Everything else is 100% automated!)" -ForegroundColor DarkGray
Write-Host ""
