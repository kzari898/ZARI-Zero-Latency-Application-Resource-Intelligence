// ============================================================
//  models/ram_metrics.dart
// ============================================================

import 'package:equatable/equatable.dart';

class RamMetrics extends Equatable {
  final double totalGb;
  final double usedGb;
  final double availableGb;
  final double usagePercent;
  final DateTime timestamp;
  final List<ProcessInfo> topProcesses;

  const RamMetrics({
    required this.totalGb,
    required this.usedGb,
    required this.availableGb,
    required this.usagePercent,
    required this.timestamp,
    this.topProcesses = const [],
  });

  double get freeGb => totalGb - usedGb;

  factory RamMetrics.fromMap(Map<String, dynamic> map) => RamMetrics(
    totalGb:      (map['total_gb']      as num).toDouble(),
    usedGb:       (map['used_gb']       as num).toDouble(),
    availableGb:  (map['available_gb']  as num).toDouble(),
    usagePercent: (map['usage_percent'] as num).toDouble(),
    timestamp: map['timestamp'] != null
        ? DateTime.fromMillisecondsSinceEpoch(
            map['timestamp'] is int
                ? map['timestamp'] as int
                : (map['timestamp'] as num).toInt())
        : DateTime.now(),
    topProcesses: (map['top_processes'] as List? ?? [])
        .map((e) => ProcessInfo.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );

  Map<String, dynamic> toMap() => {
    'total_gb':      totalGb,
    'used_gb':       usedGb,
    'available_gb':  availableGb,
    'usage_percent': usagePercent,
    'timestamp':     timestamp.millisecondsSinceEpoch,
    'top_processes': topProcesses.map((p) => p.toMap()).toList(),
  };

  @override
  List<Object?> get props => [totalGb, usedGb, availableGb, usagePercent, timestamp];
}

// ── Process info ─────────────────────────────────────────────
class ProcessInfo extends Equatable {
  final int pid;
  final String name;
  final String? windowTitle; // visible window title from C++ EnumWindows
  final double memoryMb;
  final double cpuPercent;
  final bool isZombie;
  final String status;

  const ProcessInfo({
    required this.pid,
    required this.name,
    this.windowTitle,
    required this.memoryMb,
    required this.cpuPercent,
    required this.isZombie,
    required this.status,
  });

  /// Set of Windows system internal process/window names to ignore in telemetry.
  static const Set<String> systemProcesses = {
    'applicationframehost',
    'systemsettings',
    'textinputhost',
    'lockapp',
    'shellexperiencehost',
    'searchhost',
    'startmenuexperiencehost',
    'runtimebroker',
    'speechruntime',
    'securityhealthsystray',
    'useroobebroker',
    'settingssynchost',
    'peopleexperiencehost',
    'phoneexperiencehost',
    'gamebarftserver',
    'hxtsr',
    'dllhost',
    'conhost',
    'svchost',
    'csrss',
    'dwm',
    'lsass',
    'services',
    'wininit',
    'winlogon',
    'sihost',
    'taskhostw',
    'ctfmon',
    'fontdrvhost',
    'microsoftedgeupdate',
    'msmpeng',
    'nissrv',
    'spoolsv',
    'compattelrunner',
    'wudfhost',
    'wmiprvse',
    'program manager',
    'windows input experience',
  };

  /// Map of known executable/process names to user-friendly display labels.
  static const Map<String, String> knownNames = {
    // ── Browsers ──────────────────────────────────────────
    'chrome':               'Chrome',
    'msedge':               'Edge',
    'firefox':              'Firefox',
    'opera':                'Opera',
    'brave':                'Brave',
    'vivaldi':              'Vivaldi',
    'arc':                  'Arc Browser',
    // ── Code editors & IDEs ───────────────────────────────
    'code':                 'VS Code',
    'cursor':               'Cursor',
    'atom':                 'Atom',
    'sublime_text':         'Sublime Text',
    'devenv':               'Visual Studio',
    // ── JetBrains suite & Android Studio ───────────────────
    'studio64':             'Android Studio',
    'studio':               'Android Studio',
    'androidstudio':        'Android Studio',
    'android_studio':       'Android Studio',
    'idea64':               'IntelliJ IDEA',
    'idea':                 'IntelliJ IDEA',
    'webstorm64':           'WebStorm',
    'webstorm':             'WebStorm',
    'pycharm64':            'PyCharm',
    'pycharm':              'PyCharm',
    'clion64':              'CLion',
    'clion':                'CLion',
    'datagrip64':           'DataGrip',
    'datagrip':             'DataGrip',
    'rubymine64':           'RubyMine',
    'rubymine':             'RubyMine',
    'goland64':             'GoLand',
    'goland':               'GoLand',
    'rider64':              'Rider',
    'rider':                'Rider',
    'phpstorm64':           'PhpStorm',
    'phpstorm':             'PhpStorm',
    'dataspell64':          'DataSpell',
    'fleet':                'Fleet',
    // ── Microsoft Office ──────────────────────────────────
    'winword':              'Word',
    'excel':                'Excel',
    'powerpnt':             'PowerPoint',
    'outlook':              'Outlook',
    'onenote':              'OneNote',
    'mspub':                'Publisher',
    'msaccess':             'Access',
    // ── Communication ─────────────────────────────────────
    'discord':              'Discord',
    'slack':                'Slack',
    'teams':                'Teams',
    'zoom':                 'Zoom',
    'skype':                'Skype',
    'signal':               'Signal',
    'telegram':             'Telegram',
    'whatsapp':             'WhatsApp',
    'whatsapp.root':        'WhatsApp',
    'whatsapp.desktop':     'WhatsApp',
    'wechat':               'WeChat',
    // ── System tools ──────────────────────────────────────
    'explorer':             'File Explorer',
    'taskmgr':              'Task Manager',
    'cmd':                  'Command Prompt',
    'powershell':           'PowerShell',
    'windowsterminal':      'Windows Terminal',
    'wt':                   'Windows Terminal',
    'mstsc':                'Remote Desktop',
    'regedit':              'Registry Editor',
    'mmc':                  'Management Console',
    'snippingtool':         'Snipping Tool',
    'screensketch':         'Snip & Sketch',
    'calculator':           'Calculator',
    'mspaint':              'Paint',
    'paint':                'Paint',
    'notepad':              'Notepad',
    'notepad++':            'Notepad++',
    'runtimebroker':        'Runtime Broker',
    'searchhost':           'Windows Search',
    'dllhost':              'COM Surrogate',
    'procexp64':            'Process Explorer',
    'procexp':              'Process Explorer',
    // ── Developer tools ───────────────────────────────────
    'zari':                 'ZARI',
    'githubdesktop':        'GitHub Desktop',
    'postman':              'Postman',
    'insomnia':             'Insomnia',
    'docker':               'Docker',
    'git':                  'Git',
    'python':               'Python',
    'python3':              'Python',
    'node':                 'Node.js',
    'java':                 'Java',
    // ── Media ─────────────────────────────────────────────
    'spotify':              'Spotify',
    'vlc':                  'VLC',
    'obs64':                'OBS Studio',
    'obs32':                'OBS Studio',
    'obs':                  'OBS Studio',
    'potplayer64':          'PotPlayer',
    'mpchc64':              'MPC-HC',
    'itunes':               'iTunes',
    'foobar2000':           'foobar2000',
    // ── Gaming ────────────────────────────────────────────
    'steam':                'Steam',
    'epicgameslauncher':    'Epic Games',
    'xboxpcapp':            'Xbox',
    'origin':               'EA App',
    'riotclientservices':   'Riot Client',
    'leagueclient':         'League of Legends',
    'valorant':             'Valorant',
    // ── Creative ──────────────────────────────────────────
    'photoshop':            'Photoshop',
    'illustrator':          'Illustrator',
    'premierepro':          'Premiere Pro',
    'premiere pro':         'Premiere Pro',
    'afterfx':              'After Effects',
    'after effects':        'After Effects',
    'lightroom':            'Lightroom',
    'blender':              'Blender',
    'figma':                'Figma',
    'figma_agent':          'Figma',
    'xd':                   'Adobe XD',
    'audacity':             'Audacity',
    'handbrake':            'HandBrake',
    'kodi':                 'Kodi',
    'plex':                 'Plex',
    'stremio':              'Stremio',
    // ── More Developer Tools ───────────────────────────────
    'sublime':              'Sublime Text',
    'unity':                'Unity Editor',
    'unityhub':             'Unity Hub',
    'unrealeditor':         'Unreal Editor',
    'dbeaver':              'DBeaver',
    'navicat':              'Navicat',
    'sqlyog':               'SQLyog',
    'gitkraken':            'GitKraken',
    'sourcetree':           'SourceTree',
    'putty':                'PuTTY',
    'wireshark':            'Wireshark',
    'fiddler':              'Fiddler',
    'antigravity':          'Antigravity',
    'flutter':              'Flutter',
    'dart':                 'Dart',
    // ── More Games & Launchers ─────────────────────────────
    'minecraft':            'Minecraft',
    'javaw':                'Java / Minecraft',
    'genshinimpact':        'Genshin Impact',
    'honkaistarrail':       'Honkai: Star Rail',
    'csgo':                 'Counter-Strike',
    'cs2':                  'Counter-Strike 2',
    'dota2':                'Dota 2',
    'gta5':                 'GTA V',
    'cyberpunk2077':        'Cyberpunk 2077',
    'fortniteclient-win64-shipping': 'Fortnite',
    'fortnite':             'Fortnite',
    'overwatch':            'Overwatch',
    'robloxplayerbeta':     'Roblox',
    'roblox':               'Roblox',
    'battlenet':            'Battle.net',
    'galaxyclient':         'GOG Galaxy',
    'ubisoftconnect':       'Ubisoft Connect',
    'upc':                  'Ubisoft Connect',
    // ── Utilities & Remote Access ──────────────────────────
    'winrar':               'WinRAR',
    '7zfm':                 '7-Zip',
    'thunderbird':          'Thunderbird',
    'vmware':               'VMware',
    'virtualboxvm':         'VirtualBox',
    'virtualbox':           'VirtualBox',
    'acrobat':              'Adobe Acrobat',
    'acrord32':             'Acrobat Reader',
    'msedgewebview2':       'Edge WebView',
    'msedgewebview':        'Edge WebView',
    'webview2':             'Edge WebView',
    'microsoftedgewebview2':'Edge WebView',
    'msixinstaller':        'App Installer',
    'anydesk':              'AnyDesk',
    'teamviewer':           'TeamViewer',
    'parsec':               'Parsec',
    'keepass':              'KeePass',
    '1password':            '1Password',
    'bitwarden':            'Bitwarden',
    'everything':           'Everything',
    'sharex':               'ShareX',
    'lightshot':            'Lightshot',
    'flameshot':            'Flameshot',
    'hwinfo64':             'HWiNFO',
    'cpuz':                 'CPU-Z',
    'gpuz':                 'GPU-Z',
    'msiafterburner':       'MSI Afterburner',
    'ccleaner64':           'CCleaner',
    'ccleaner':             'CCleaner',
    'bleachbit':            'BleachBit',
    'rufus':                'Rufus',
    'balenaetcher':         'balenaEtcher',
    'tor':                  'Tor Browser',
    'librewolf':            'LibreWolf',
    'waterfox':             'Waterfox',
    'zen':                  'Zen Browser',
  };

  /// Dynamic registry populated at runtime from system shortcut inspection / InstalledAppsService
  static final Map<String, String> _dynamicFriendlyNames = {};

  /// Registers a runtime-discovered mapping (e.g. from Start Menu shortcut or registry display name).
  static void registerDynamicFriendlyName(String rawName, String friendlyName) {
    if (rawName.trim().isEmpty || friendlyName.trim().isEmpty) return;
    var n = rawName.trim().toLowerCase();
    if (n.endsWith('.exe')) n = n.substring(0, n.length - 4);
    _dynamicFriendlyNames[n] = friendlyName.trim();
  }

  /// Returns true if the process name or window title represents an internal OS component.
  static bool isSystemProcess(String rawName, [String? windowTitle]) {
    var n = rawName.trim().toLowerCase();
    if (n.endsWith('.exe')) n = n.substring(0, n.length - 4);
    if (systemProcesses.contains(n)) return true;

    if (windowTitle != null && windowTitle.trim().isNotEmpty) {
      final wt = windowTitle.trim().toLowerCase();
      if (systemProcesses.contains(wt)) return true;
    }
    return false;
  }

  /// Intelligent fallback heuristic that formats any unknown application name into a clean, readable display title.
  static String smartFormat(String rawName) {
    var n = rawName.trim();
    if (n.isEmpty) return 'Unknown';
    if (n.toLowerCase().endsWith('.exe')) {
      n = n.substring(0, n.length - 4).trim();
    }
    if (n.isEmpty) return 'Unknown';

    // 1. Check known static or dynamic mappings
    final lower = n.toLowerCase();
    final dynamicMapped = _dynamicFriendlyNames[lower];
    if (dynamicMapped != null) return dynamicMapped;

    final staticMapped = knownNames[lower];
    if (staticMapped != null) return staticMapped;

    // 2. If it contains spaces and looks already formatted, return as-is
    if (n.contains(' ') && n[0] == n[0].toUpperCase()) {
      return n;
    }

    // 3. Strip common architecture suffixes (e.g. _x64, _win64, _64, 64, 32)
    var cleaned = n;
    cleaned = cleaned.replaceAll(RegExp(r'_(x64|x86|win64|win32|64|32)$', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'-(x64|x86|win64|win32|64|32)$', caseSensitive: false), '');
    if (cleaned.length > 4) {
      cleaned = cleaned.replaceAll(RegExp(r'(64|32)$', caseSensitive: false), '');
    }

    // 4. Split camelCase / PascalCase into distinct words
    cleaned = cleaned.replaceAllMapped(
      RegExp(r'([a-z0-9])([A-Z])'),
      (match) => '${match[1]} ${match[2]}',
    );
    cleaned = cleaned.replaceAllMapped(
      RegExp(r'([A-Z]+)([A-Z][a-z])'),
      (match) => '${match[1]} ${match[2]}',
    );

    // 5. Replace delimiters with space
    cleaned = cleaned.replaceAll(RegExp(r'[_\-\.]+'), ' ').trim();

    // 6. Proper Title Casing for each word
    final words = cleaned.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) {
      if (w.length == 1) return w.toUpperCase();
      return w[0].toUpperCase() + w.substring(1);
    }).toList();

    return words.isEmpty ? n : words.join(' ');
  }

  /// Converts any process name or executable string to a clean, friendly display name.
  static String getFriendlyName(String rawName) {
    var n = rawName.trim();
    if (n.toLowerCase().endsWith('.exe')) {
      n = n.substring(0, n.length - 4);
    }
    final lower = n.toLowerCase();
    final dynamicMapped = _dynamicFriendlyNames[lower];
    if (dynamicMapped != null) return dynamicMapped;

    final mapped = knownNames[lower];
    if (mapped != null) return mapped;

    return smartFormat(n);
  }

  /// Human-readable display name.
  String get displayName => getFriendlyName(name);

  factory ProcessInfo.fromMap(Map<String, dynamic> m) => ProcessInfo(
    pid:         m['pid'] as int,
    name:        m['name'] as String,
    windowTitle: m['window_title'] as String?,
    memoryMb:    (m['memory_mb'] as num).toDouble(),
    cpuPercent:  (m['cpu_percent'] as num).toDouble(),
    isZombie:    m['is_zombie'] as bool? ?? false,
    status:      m['status'] as String? ?? 'running',
  );

  Map<String, dynamic> toMap() => {
    'pid':          pid,
    'name':         name,
    'window_title': windowTitle,
    'memory_mb':    memoryMb,
    'cpu_percent':  cpuPercent,
    'is_zombie':    isZombie,
    'status':       status,
  };

  @override
  List<Object?> get props => [pid, name, memoryMb, cpuPercent, isZombie];
}