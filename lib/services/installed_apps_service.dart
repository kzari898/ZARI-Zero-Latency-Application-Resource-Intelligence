// ============================================================
//  services/installed_apps_service.dart
//  Universal, real-system installed applications & games discovery
//  for Windows (Win32 desktop apps, UWP/Store apps, multi-drive games).
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/ram_metrics.dart';
import 'app_launcher_service.dart';
import 'app_name_matcher.dart';
import 'game_mode_service.dart';

class InstalledAppsService {
  InstalledAppsService._();
  static final InstalledAppsService instance = InstalledAppsService._();

  List<String> _cachedApps = [];
  DateTime? _scannedAt;
  bool _isScanning = false;

  /// Re-scan this often, so installs and uninstalls during a session are seen
  /// (same cadence as the engine's InstalledApps scan).
  static const Duration rescanAfter = Duration(minutes: 10);

  /// Get cached list or scan host machine dynamically
  Future<List<String>> getInstalledApps({bool forceRefresh = false}) async {
    final fresh = _scannedAt != null && DateTime.now().difference(_scannedAt!) < rescanAfter;
    if (_cachedApps.isNotEmpty && !forceRefresh && fresh) {
      return _cachedApps;
    }
    if (_isScanning) {
      return _cachedApps;
    }

    _isScanning = true;
    try {
      if (Platform.isWindows) {
        final apps = await _scanWindowsApps();
        if (apps.isNotEmpty) {
          _cachedApps = apps;
          _scannedAt = DateTime.now();
          return _cachedApps;
        }
      }
    } catch (e) {
      debugPrint('[InstalledAppsService] Error scanning installed apps: $e');
    } finally {
      _isScanning = false;
    }

    return _cachedApps;
  }

  /// Returns true if the given app name matches any discovered installed application or game
  bool isAppInstalled(String appName) {
    if (_cachedApps.isEmpty) return true; // if not yet scanned, don't over-filter
    return AppNameMatcher.anyMatch(_cachedApps, appName);
  }

  /// Scans Windows Start Menu, Registry, Desktop/StartMenu Shortcuts, Game folders across all drives
  Future<List<String>> _scanWindowsApps() async {
    final Set<String> discovered = {};

    const psScript = r"""
$found = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)

function Add-App($name, $target) {
  if (-not $name) { return }
  $clean = $name.Trim()
  if ($clean.Length -lt 2) { return }
  if (-not $found.ContainsKey($clean)) {
    $found[$clean] = $target
  }
}

# 1. Start Menu apps & UWP (Filter out system noise and dead shortcuts)
Get-StartApps | Where-Object { 
  $_.Name -and 
  $_.Name -notmatch 'prompt|powershell|cmd|terminal|bash|verifier|debugger|defrag|cleanup|troubleshoot|management|component services|odbc|narrator|magnifier|recording|recovery' 
} | ForEach-Object {
  $id = $_.AppID
  if (-not $id) { return }

  # Dead shortcut validation: if AppID is a file path, verify it exists on disk!
  if ($id -match '^[A-Za-z]:\\' -and (-not (Test-Path -LiteralPath $id))) {
    return
  }

  $launchCmd = $id
  if ($id -match '^[A-Za-z]:\\') {
    $launchCmd = $id
  } elseif ($id -match '^steam://') {
    $launchCmd = $id
  } else {
    $launchCmd = "shell:AppsFolder\$id"
  }

  Add-App $_.Name $launchCmd
}

# 2. Registry apps (skip leftovers whose install files no longer exist & system patches)
function Test-ValidApp($p) {
  if ($p.DisplayName -match 'Compatibility Fix Database|Security Update|Update for|Hotfix|\(KB\d+\)') {
    return $false
  }
  $loc = $p.InstallLocation
  if ($loc -and (Test-Path -LiteralPath $loc.Trim('"'))) { return $true }
  $icon = $p.DisplayIcon
  if ($icon) {
    $ip = ($icon -split ',')[0].Trim('"')
    if ($ip -match '^[A-Za-z]:\\' -and (Test-Path -LiteralPath $ip)) { return $true }
  }
  if ($p.UninstallString) {
    $un = ($p.UninstallString -split '"')[1]
    if (-not $un) { $un = ($p.UninstallString -split ' ')[0] }
    if ($un -and (Test-Path -LiteralPath $un) -and $un -notmatch 'msiexec|sdbinst') {
      return $true
    }
  }
  return $false
}
$regPaths = @(
  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
Get-ItemProperty $regPaths -ErrorAction SilentlyContinue | 
  Where-Object { $_.DisplayName -and -not $_.SystemComponent -and -not $_.ParentKeyName -and (Test-ValidApp $_) } | 
  ForEach-Object {
    $target = ""
    $icon = $_.DisplayIcon
    if ($icon) {
      $ip = ($icon -split ',')[0].Trim('"')
      if ($ip -match '\.exe$' -and (Test-Path -LiteralPath $ip)) { $target = $ip }
    }
    Add-App $_.DisplayName $target
  }

# 3. Desktop & Start Menu Shortcuts (strictly require valid target path)
$shortcutPaths = @(
  [System.Environment]::GetFolderPath('Desktop'),
  'C:\Users\Public\Desktop',
  "$env:APPDATA\Microsoft\Windows\Start Menu\Programs",
  "$env:ProgramData\Microsoft\Windows\Start Menu\Programs"
)
$wsh = New-Object -ComObject WScript.Shell
Get-ChildItem -Path $shortcutPaths -Filter *.lnk -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
  $t = $null
  try { $t = $wsh.CreateShortcut($_.FullName).TargetPath } catch {}
  if ($t -and (Test-Path -LiteralPath $t)) {
    # Skip command prompt, powershell, installers, uninstallers target executables
    if ($t -notmatch 'cmd\.exe|powershell\.exe|conhost\.exe|unins\w*\.exe|setup\.exe|msiexec\.exe') {
      Add-App $_.BaseName $t
    }
  }
}

# 4. Games directories across all drives (e.g. C:, D:, E:, F:, G:)
$drives = Get-PSDrive -PSProvider FileSystem | Select-Object -ExpandProperty Root
foreach ($d in $drives) {
  $gameFolders = @(
    (Join-Path $d "Games"),
    (Join-Path $d "SteamLibrary\steamapps\common"),
    (Join-Path $d "Steam\steamapps\common"),
    (Join-Path $d "Program Files\Steam\steamapps\common"),
    (Join-Path $d "Program Files (x86)\Steam\steamapps\common"),
    (Join-Path $d "Epic Games"),
    (Join-Path $d "Riot Games"),
    (Join-Path $d "GOG Games"),
    (Join-Path $d "GOG Galaxy\Games"),
    (Join-Path $d "Ubisoft\Ubisoft Game Launcher\games"),
    (Join-Path $d "Program Files\Ubisoft\Ubisoft Game Launcher\games"),
    (Join-Path $d "Program Files (x86)\Ubisoft\Ubisoft Game Launcher\games"),
    (Join-Path $d "Origin Games"),
    (Join-Path $d "EA Games"),
    (Join-Path $d "XboxGames"),
    (Join-Path $d "ModifiableWindowsApps")
  )
  foreach ($gf in $gameFolders) {
    if (Test-Path $gf) {
      Get-ChildItem -Path $gf -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $hasExe = Get-ChildItem -LiteralPath $_.FullName -Filter *.exe -Recurse -Depth 3 -File -ErrorAction SilentlyContinue | 
          Where-Object { $_.Name -notmatch 'crash|report|unins|setup|helper|patcher|directx|redist' } | 
          Select-Object -First 1
        if ($hasExe) { 
          Add-App ("[GAME]:" + $_.Name) $hasExe.FullName 
        }
      }
    }
  }
}

foreach ($k in $found.Keys) {
  "$k<===>$($found[$k])"
}
""";

    try {
      // Base64 encode in UTF-16LE for PowerShell EncodedCommand (avoids shell character stripping)
      final bytes = <int>[];
      for (final codeUnit in psScript.codeUnits) {
        bytes.add(codeUnit & 0xFF);
        bytes.add((codeUnit >> 8) & 0xFF);
      }
      final base64Encoded = base64.encode(bytes);

      final result = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-EncodedCommand',
          base64Encoded,
        ],
        runInShell: false,
      ).timeout(const Duration(seconds: 30));

      if (result.exitCode == 0 && result.stdout is String) {
        final lines = (result.stdout as String).split(RegExp(r'[\r\n]+'));
        for (final rawLine in lines) {
          if (rawLine.trim().isEmpty) continue;
          final parts = rawLine.split('<===>');
          final rawName = parts[0];
          final target = parts.length > 1 ? parts[1].trim() : '';

          final isGameTag = rawName.startsWith('[GAME]:');
          final line = isGameTag ? rawName.substring(7) : rawName;
          final clean = _sanitizeAppName(line);
          if (clean != null) {
            discovered.add(clean);
            ProcessInfo.registerDynamicFriendlyName(line, clean);
            ProcessInfo.registerDynamicFriendlyName(clean, clean);

            if (target.isNotEmpty) {
              AppLauncherService.registerLaunchTarget(clean, target);
              AppLauncherService.registerLaunchTarget(line, target);
              AppLauncherService.registerLaunchTarget(rawName, target);
            }

            // Dynamically register discovered games so GameModeService automatically identifies them
            if (isGameTag) {
              GameModeNotifier.registerDynamicGame(clean);
              GameModeNotifier.registerDynamicGame(line);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[InstalledAppsService] PowerShell scan warning: $e');
    }

    final list = discovered.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return list;
  }

  /// Sanitizes raw app name strings, filtering out setups, SDKs, prompts, docs, and noise
  String? _sanitizeAppName(String raw) {
    String name = raw.trim();
    if (name.length < 2) return null;

    final lower = name.toLowerCase();

    // Blacklist prompts, shells, terminals, setups, installers, internal OS tools
    final blacklistedPatterns = [
      // Prompts, Shells & Terminals
      'powershell',
      'command prompt',
      'cmd',
      'terminal',
      'bash',
      'prompt',
      'wsl',
      'ubuntu',
      'git cmd',
      'git bash',
      'git faqs',
      'git release notes',

      // Setups, Installers, Uninstallers, Updates
      'uninstall',
      'unins000',
      'installer',
      'setup',
      'updater',
      'troubleshooter',
      'install additional tools',
      'redistributable',
      'prerequisites',
      'framework',
      'clr types',
      'add-in',

      // SDKs, Native Developer Tooling internals
      'software development kit',
      '.net sdk',
      'cert kit',
      'native tools',
      'cross tools',
      'application verifier',
      'debuggable package manager',
      'gpuview',
      'performance analyzer',
      'performance recorder',
      'sdk addon',
      'vs_coreeditorfonts',

      // Documentation, Manuals, Samples
      'documentation',
      'manual',
      'readme',
      'release notes',
      'user guide',
      'help file',
      'faqs',
      'sample apps',
      'sample uwp',
      'sample desktop',
      'module docs',
      'get help',
      'get started',
      'feedback hub',
      'tools for desktop apps',
      'tools for uwp apps',
      'website',

      // OS internal maintenance utilities
      'odbc data sources',
      'component services',
      'computer management',
      'defragment',
      'disk cleanup',
      'dfrgui',
      'event viewer',
      'iscsi initiator',
      'local security policy',
      'memory diagnostic',
      'performance monitor',
      'print management',
      'recovery drive',
      'recoverydrive',
      'registry editor',
      'resource monitor',
      'security configuration',
      'system configuration',
      'system information',
      'task scheduler',
      'windows defender firewall',
      'windows tools',
      'character map',
      'live captions',
      'livecaptions',
      'narrator',
      'magnifier',
      'magnify',
      'on-screen keyboard',
      'steps recorder',
      'voice access',
      'voiceaccess',
      'office language preferences',
      'recording manager',
      'spreadsheet compare',
      'telemetry log',
      'windows backup',
      'windows fax and scan',
      'applicationframehost',
      'systemsettings',
      'textinputhost',
      'whatsapp.root',
      'administrative tools',
      'openal',
      'webadvisor by mcafee',
      'speed',
      'click to do',
      'idle (python',
      'python launcher',
      'services',
      'compatibility fix database',
      'application compatibility',
      'fix database',
      'sdbinst',
    ];

    for (final pattern in blacklistedPatterns) {
      if (lower.contains(pattern)) return null;
    }

    // Standalone single word commands like 'Run' or standalone 'Git'
    if (lower == 'run' || lower == 'node.js' || lower == 'git' || lower == 'git gui') return null;

    // Remove file extensions if present
    if (name.toLowerCase().endsWith('.exe') || name.toLowerCase().endsWith('.lnk')) {
      name = name.substring(0, name.length - 4).trim();
    }

    // Normalize specific popular names & version variations
    if (RegExp(r'^Antigravity', caseSensitive: false).hasMatch(name)) {
      name = 'Antigravity';
    } else if (RegExp(r'^Burp Suite', caseSensitive: false).hasMatch(name)) {
      name = 'Burp Suite';
    } else if (RegExp(r'Visual Studio Code', caseSensitive: false).hasMatch(name)) {
      name = 'Visual Studio Code';
    } else if (RegExp(r'Visual Studio (?:Community )?2022', caseSensitive: false).hasMatch(name)) {
      name = 'Visual Studio 2022';
    } else if (RegExp(r'^Python 3\.\d+', caseSensitive: false).hasMatch(name)) {
      name = 'Python 3.12';
    } else if (RegExp(r'^Cisco Packet Tracer', caseSensitive: false).hasMatch(name)) {
      name = 'Cisco Packet Tracer';
    } else if (RegExp(r'^Sticky Notes', caseSensitive: false).hasMatch(name)) {
      name = 'Sticky Notes';
    } else if (RegExp(r'^Outlook', caseSensitive: false).hasMatch(name)) {
      name = 'Outlook';
    } else if (RegExp(r'^(?:Microsoft|Windows)\s+Store$', caseSensitive: false).hasMatch(name)) {
      name = 'Microsoft Store';
    } else if (RegExp(r'^(?:Windows\s+)?Media\s+Player(?:\s+Legacy)?$', caseSensitive: false).hasMatch(name)) {
      name = 'Media Player';
    } else if (RegExp(r'Intel.*Graphics Command Center', caseSensitive: false).hasMatch(name)) {
      name = 'Intel Graphics Command Center';
    } else if (RegExp(r'^Microsoft 365 Apps', caseSensitive: false).hasMatch(name)) {
      return null;
    }

    if (name.length < 2) return null;
    return name;
  }
}

// ══════════════════════════════════════════════════════════════
//  Riverpod Provider
// ══════════════════════════════════════════════════════════════
final installedAppsProvider =
    AsyncNotifierProvider<InstalledAppsNotifier, List<String>>(
        InstalledAppsNotifier.new);

class InstalledAppsNotifier extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() async {
    // Rebuild every rescan period so screens and the preload filter pick up
    // installs / uninstalls without restarting the app.
    final timer = Timer(InstalledAppsService.rescanAfter, ref.invalidateSelf);
    ref.onDispose(timer.cancel);
    return InstalledAppsService.instance.getInstalledApps();
  }

  /// Forces a re-scan of the host computer's apps and games
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => InstalledAppsService.instance.getInstalledApps(forceRefresh: true),
    );
  }
}
