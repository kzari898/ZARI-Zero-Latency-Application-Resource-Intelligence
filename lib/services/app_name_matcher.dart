// ============================================================
//  services/app_name_matcher.dart
//  Single source of truth for "are these two names the same app?"
//  Used to match installed apps <-> running processes <-> usage
//  history <-> pinned / blacklisted entries.
// ============================================================

class AppNameMatcher {
  AppNameMatcher._();

  static final RegExp _exeSuffix = RegExp(r'\.exe$');
  static final RegExp _nonAlnum = RegExp(r'[^a-z0-9]');

  /// Common short/process names -> canonical installed-app names.
  static const Map<String, String> _aliases = {
    'code': 'visualstudiocode',
    'vscode': 'visualstudiocode',
    'chrome': 'googlechrome',
    'msedge': 'microsoftedge',
    'edge': 'microsoftedge',
    'winword': 'word',
    'microsoftword': 'word',
    'microsoftexcel': 'excel',
    'powerpnt': 'powerpoint',
    'microsoftpowerpoint': 'powerpoint',
    'microsoftoutlook': 'outlook',
    'msteams': 'microsoftteams',
    'teams': 'microsoftteams',
    'explorer': 'fileexplorer',
    'studio64': 'androidstudio',
    'devenv': 'visualstudio2022',
    'visualstudio': 'visualstudio2022',
    'mspaint': 'paint',
    'calculatorapp': 'calculator',
    'calc': 'calculator',
    'spotifymusic': 'spotify',
    'whatsappdesktop': 'whatsapp',
    // Microsoft Store & Windows Store variants
    'winstore': 'microsoftstore',
    'winstoreapp': 'microsoftstore',
    'windowsstore': 'microsoftstore',
    'storedesktopextension': 'microsoftstore',
    'store': 'microsoftstore',
    // Media Player & Groove Music variants
    'microsoftmediaplayer': 'mediaplayer',
    'windowsmediaplayer': 'mediaplayer',
    'windowsmediaplayerlegacy': 'mediaplayer',
    'wmplayer': 'mediaplayer',
    'zunemusic': 'mediaplayer',
    'groovemusic': 'mediaplayer',
    'groove': 'mediaplayer',
  };

  static final Map<String, String> _cache = {};

  /// Lower-case, strip ".exe" and every non alphanumeric char, apply aliases.
  static String canonical(String raw) {
    final cached = _cache[raw];
    if (cached != null) return cached;
    final n = raw
        .trim()
        .toLowerCase()
        .replaceAll(_exeSuffix, '')
        .replaceAll(_nonAlnum, '');
    final result = _aliases[n] ?? n;
    if (_cache.length > 5000) _cache.clear();
    _cache[raw] = result;
    return result;
  }

  /// Compares two already-canonical names.
  static bool sameCanonical(String x, String y) {
    if (x.isEmpty || y.isEmpty) return false;
    if (x == y) return true;
    final shorter = x.length <= y.length ? x : y;
    final longer = x.length <= y.length ? y : x;
    // "discord" vs "discordptb", "spotify" vs "spotifymusic" – but not "word" vs "wordpad".
    return shorter.length >= 5 && longer.startsWith(shorter);
  }

  static bool sameApp(String a, String b) =>
      sameCanonical(canonical(a), canonical(b));

  /// True if [name] matches any entry in [list].
  static bool anyMatch(Iterable<String> list, String name) {
    final c = canonical(name);
    for (final e in list) {
      if (sameCanonical(canonical(e), c)) return true;
    }
    return false;
  }

  /// Returns the first item in [list] that matches [name], or null.
  static String? findMatch(Iterable<String> list, String name) {
    final c = canonical(name);
    for (final e in list) {
      if (sameCanonical(canonical(e), c)) return e;
    }
    return null;
  }
}
