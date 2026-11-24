# ==============================================================
#  build_windows_release.ps1
#  Builds the Flutter app + ZariBackend engine and packages them
#  with a one-click installer into <project>\windows-release\.
#  The folder is deleted and rebuilt on every run.
#
#    powershell -ExecutionPolicy Bypass -File scripts\build_windows_release.ps1
# ==============================================================
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$out  = Join-Path $root 'windows-release'
$pkg  = Join-Path $out 'ZARI'

Push-Location $root
try {
    flutter build windows --release
    if ($LASTEXITCODE) { throw "flutter build windows failed ($LASTEXITCODE)" }
    dotnet publish ZariBackend\ZariBackend.csproj -c Release
    if ($LASTEXITCODE) { throw "dotnet publish failed ($LASTEXITCODE)" }
} finally { Pop-Location }

if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force "$pkg\app", "$pkg\engine\models", "$pkg\scripts" | Out-Null

# App: Flutter release bundle without link-time files (.lib/.exp are not needed to run)
Copy-Item "$root\build\windows\x64\runner\Release\*" "$pkg\app" -Recurse -Exclude '*.lib', '*.exp'
# MSVC runtime next to the exe, so PCs without the VC++ Redistributable still start it
foreach ($dll in 'msvcp140.dll', 'msvcp140_1.dll', 'msvcp140_2.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    $p = Join-Path $env:WINDIR "System32\$dll"
    if (Test-Path $p) { Copy-Item $p "$pkg\app" }
}

# Engine: self-contained single exe (no .NET install needed) + current models
Copy-Item "$root\ZariBackend\bin\Release\net9.0-windows\win-x64\publish\ZariBackend.exe" "$pkg\engine"
Copy-Item "$root\assets\models\*" "$pkg\engine\models"

# Background-task + watchdog installers, and the retrain scripts the engine calls
foreach ($f in 'install_background_collector.ps1', 'uninstall_background_collector.ps1', 'ZARI_Watchdog.vbs',
               'auto_retrain_service.py') {
    Copy-Item "$root\scripts\$f" "$pkg\scripts"
}
Copy-Item "$root\scripts\windows-installer\*" $pkg

Compress-Archive -Path $pkg -DestinationPath "$out\ZARI-windows.zip"
$mb = [math]::Round((Get-Item "$out\ZARI-windows.zip").Length / 1MB, 1)
Write-Host "`n  [OK] $out\ZARI-windows.zip ($mb MB)" -ForegroundColor Green
