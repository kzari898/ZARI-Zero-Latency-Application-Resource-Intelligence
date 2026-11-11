// ============================================================
//  services/app_launcher_service.dart
//  Translates human-readable friendly app names to proper Windows
//  executables, URI protocols, or commands, launching them
//  cleanly without 'Windows cannot find ...' error dialogs.
// ============================================================

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'app_name_matcher.dart';

class AppLauncherService {
  AppLauncherService._();

  /// Dynamically registered launch targets discovered at runtime by [InstalledAppsService]
  static final Map<String, String> _dynamicTargets = {};

  /// Dynamically registers a launch target (executable path, AUMID, or URI scheme) for an app
  static void registerLaunchTarget(String appName, String target) {
    if (appName.isEmpty || target.isEmpty) return;
    final cleanTarget = target.trim();
    final rawKey = appName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    _dynamicTargets[rawKey] = cleanTarget;
    _dynamicTargets[AppNameMatcher.canonical(appName)] = cleanTarget;
    _dynamicTargets[appName.toLowerCase().trim()] = cleanTarget;
  }

  /// Comprehensive mapping of canonical names -> Windows executable / protocol command
  static const Map<String, String> _knownLaunchTargets = {
    // Browsers
    'microsoftedge': 'msedge',
    'edge': 'msedge',
    'chrome': 'chrome',
    'googlechrome': 'chrome',
    'firefox': 'firefox',
    'brave': 'brave',
    'opera': 'opera',

    // Microsoft Office & Productivity
    'word': 'winword',
    'microsoftword': 'winword',
    'excel': 'excel',
    'microsoftexcel': 'excel',
    'powerpoint': 'powerpnt',
    'microsoftpowerpoint': 'powerpnt',
    'outlook': 'outlook',
    'microsoftoutlook': 'outlook',
    'onenote': 'onenote',
    'access': 'msaccess',
    'microsoftaccess': 'msaccess',
    'teams': 'msteams:',
    'microsoftteams': 'msteams:',
    'copilot': 'ms-copilot:',
    'microsoft365copilot': 'ms-copilot:',
    'todo': 'ms-todo:',
    'microsofttodo': 'ms-todo:',
    'onedrive': r'shell:AppsFolder\Microsoft.SkyDrive.Desktop',
    'microsoftonedrive': r'shell:AppsFolder\Microsoft.SkyDrive.Desktop',

    // Common Windows Apps & System Tools
    'camera': 'microsoft.windows.camera:',
    'windowscamera': 'microsoft.windows.camera:',
    'calc': 'calc',
    'calculator': 'calc',
    'mspaint': 'mspaint',
    'paint': 'mspaint',
    'notepad': 'notepad',
    'notepadplusplus': 'notepad++',
    'notepad++': 'notepad++',
    'fileexplorer': 'explorer',
    'explorer': 'explorer',
    'taskmgr': 'taskmgr',
    'taskmanager': 'taskmgr',
    'settings': 'ms-settings:',
    'terminal': 'wt',
    'windowsterminal': 'wt',
    'cmd': 'cmd',
    'powershell': 'powershell',
    'snippingtool': 'snippingtool',
    'snipandsketch': 'ms-screensketch:',
    'photos': 'ms-photos:',
    'maps': 'bingmaps:',
    'windowsmaps': 'bingmaps:',
    'mail': 'outlookmail:',
    'windowsmail': 'outlookmail:',
    'calendar': 'outlookcal:',
    'windowscalendar': 'outlookcal:',
    'clock': 'ms-clock:',
    'windowsclock': 'ms-clock:',
    'alarmsandclock': 'ms-clock:',
    'news': 'bingnews:',
    'msnnews': 'bingnews:',
    'bingnews': 'bingnews:',
    'gamebar': 'ms-gamebar:',
    'xboxgamebar': 'ms-gamebar:',
    'intelgraphics': r'shell:AppsFolder\AppUp.IntelGraphicsExperience_8j3eq9eme6ctt!App',
    'intelgraphicscommandcenter': r'shell:AppsFolder\AppUp.IntelGraphicsExperience_8j3eq9eme6ctt!App',

    // Microsoft Store & Windows Apps
    'microsoftstore': 'ms-windows-store:',
    'windowsstore': 'ms-windows-store:',
    'winstore': 'ms-windows-store:',
    'winstoreapp': 'ms-windows-store:',
    'store': 'ms-windows-store:',

    // Communication & Media
    'mediaplayer': 'ms-media-player:',
    'microsoftmediaplayer': 'ms-media-player:',
    'windowsmediaplayer': 'ms-media-player:',
    'windowsmediaplayerlegacy': 'wmplayer',
    'wmplayer': 'wmplayer',
    'groove': 'ms-media-player:',
    'groovemusic': 'ms-media-player:',
    'zunemusic': 'ms-media-player:',
    'moviesandtv': 'mswindowsvideo:',
    'filmsandtv': 'mswindowsvideo:',
    'whatsapp': 'whatsapp:',
    'whatsappdesktop': 'whatsapp:',
    'spotify': 'spotify:',
    'spotifymusic': 'spotify:',
    'discord': 'discord',
    'slack': 'slack',
    'zoom': 'zoom',
    'steam': 'steam:',
    'vlc': 'vlc',
    'obs': 'obs64',
    'obsstudio': 'obs64',

    // Developer Tools & IDEs
    'code': 'code',
    'vscode': 'code',
    'visualstudiocode': 'code',
    'visualstudio': 'devenv',
    'visualstudio2022': 'devenv',
    'androidstudio': 'studio64',
    'antigravity': r'shell:AppsFolder\Google.AntigravityIDE',
    'antigravityide': r'shell:AppsFolder\Google.AntigravityIDE',

    // Games
    'combatmaster': 'steam://rungameid/2281730',
  };

  /// Returns the target command or protocol for a given friendly or process name
  static String resolveLaunchCommand(String rawAppName) {
    final rawKey = rawAppName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final dynamicDirect = _dynamicTargets[rawKey] ??
        _dynamicTargets[rawAppName.toLowerCase().trim()];
    if (dynamicDirect != null && dynamicDirect.isNotEmpty) return dynamicDirect;

    final direct = _knownLaunchTargets[rawKey];
    if (direct != null) return direct;

    final canonical = AppNameMatcher.canonical(rawAppName);
    final dynamicCanonical = _dynamicTargets[canonical];
    if (dynamicCanonical != null && dynamicCanonical.isNotEmpty) {
      return dynamicCanonical;
    }

    final mapped = _knownLaunchTargets[canonical];
    if (mapped != null) return mapped;

    return rawAppName;
  }

  /// Launches an application on Windows given its friendly or process name.
  /// Returns true if the launch command succeeded.
  static Future<bool> launchApp(String appName) async {
    if (!Platform.isWindows) {
      debugPrint('[AppLauncher] Non-Windows platform; skipping native launch: $appName');
      return false;
    }

    final target = resolveLaunchCommand(appName);
    debugPrint('[AppLauncher] Launching: "$appName" -> target: "$target"');

    try {
      // 1. Direct local executable on disk: start with its parent folder as working directory
      if (target.toLowerCase().endsWith('.exe') && File(target).existsSync()) {
        final dir = File(target).parent.path;
        final resExe = await Process.run(
          'cmd',
          ['/c', 'start', '/d', dir, '', target],
          runInShell: true,
        );
        if (resExe.exitCode == 0) return true;

        final resDirect = await Process.run(target, [], runInShell: true);
        if (resDirect.exitCode == 0) return true;
      }

      // 2. Windows modern UWP / Store apps: shell:AppsFolder\<AppID>
      if (target.startsWith(r'shell:AppsFolder\')) {
        final resExp = await Process.run('explorer.exe', [target], runInShell: true);
        if (resExp.exitCode == 0) return true;

        final resCmd = await Process.run('cmd', ['/c', 'start', '', target], runInShell: true);
        if (resCmd.exitCode == 0) return true;
      }

      // 3. Primary launch: cmd /c start "" "<target>"
      final res = await Process.run('cmd', ['/c', 'start', '', target], runInShell: true);
      if (res.exitCode == 0) return true;

      // 4. Fallback 1: cmd /c start <target>
      final res2 = await Process.run('cmd', ['/c', 'start', target], runInShell: true);
      if (res2.exitCode == 0) return true;

      // 5. Fallback 2: For Media Player, try legacy wmplayer
      if (target == 'ms-media-player:') {
        final resLegacy = await Process.run('cmd', ['/c', 'start', '', 'wmplayer'], runInShell: true);
        if (resLegacy.exitCode == 0) return true;
      }

      // 6. Fallback 3: PowerShell Start-Process for URI schemes and protocols
      if (target.contains(':')) {
        final resPs = await Process.run(
          'powershell',
          ['-NoProfile', '-Command', 'Start-Process "$target"'],
          runInShell: true,
        );
        if (resPs.exitCode == 0) return true;
      }

      return false;
    } catch (e) {
      debugPrint('[AppLauncher] Error launching $appName: $e');
      return false;
    }
  }
}
