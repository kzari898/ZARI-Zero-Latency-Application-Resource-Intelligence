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

# Engine: self-contained single exe (no .NET install needed). No model ships: a new user starts blank
# and the engine trains on their own Documents\ZARI_Data (the installer reuses a model found there).
Copy-Item "$root\ZariBackend\bin\Release\net9.0-windows\win-x64\publish\ZariBackend.exe" "$pkg\engine"

# Background-task + watchdog installers, and the retrain scripts the engine calls
foreach ($f in 'install_background_collector.ps1', 'uninstall_background_collector.ps1', 'ZARI_Watchdog.vbs',
               'auto_retrain_service.py') {
    Copy-Item "$root\scripts\$f" "$pkg\scripts"
}
Copy-Item "$root\scripts\windows-installer\*" $pkg

Compress-Archive -Path $pkg -DestinationPath "$out\ZARI-windows.zip"
$mb = [math]::Round((Get-Item "$out\ZARI-windows.zip").Length / 1MB, 1)
Write-Host "`n  [OK] $out\ZARI-windows.zip ($mb MB)" -ForegroundColor Green

# Single-file installer exe (Windows' built-in IExpress): unpacks the zip and runs Install.bat.
# IExpress can't hold folders, so it carries the zip plus a tiny setup.cmd.
# It also fails silently on paths with spaces, so it works in %TEMP% and the exe is copied out.
$exeDir = Join-Path $root 'exe'
$stage  = Join-Path $env:TEMP 'zari_iexpress'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force $exeDir, $stage | Out-Null
Copy-Item "$out\ZARI-windows.zip" $stage
Set-Content "$stage\setup.cmd" -Encoding ascii -Value @'
@echo off
set "T=%TEMP%\ZARI-setup"
if exist "%T%" rmdir /s /q "%T%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -LiteralPath '%~dp0ZARI-windows.zip' -DestinationPath '%T%' -Force"
call "%T%\ZARI\Install.bat"
'@
$target = Join-Path $stage 'ZARI-Setup.exe'
Set-Content "$stage\zari.sed" -Encoding ascii -Value @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=1
HideExtractAnimation=0
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$target
FriendlyName=ZARI Setup
AppLaunched=cmd /c setup.cmd
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
SourceFiles=SourceFiles
[Strings]
FILE0="ZARI-windows.zip"
FILE1="setup.cmd"
[SourceFiles]
SourceFiles0=$stage\
[SourceFiles0]
%FILE0%=
%FILE1%=
"@
Start-Process iexpress.exe -ArgumentList '/N', '/Q', "$stage\zari.sed" -Wait
if (-not (Test-Path $target)) { throw 'IExpress did not produce ZARI-Setup.exe' }
Copy-Item $target $exeDir -Force
Remove-Item $stage -Recurse -Force
$mb = [math]::Round((Get-Item "$exeDir\ZARI-Setup.exe").Length / 1MB, 1)
Write-Host "  [OK] $exeDir\ZARI-Setup.exe ($mb MB)" -ForegroundColor Green
