// ============================================================
//  services/game_mode_service.dart – Module 7 (FE-3, FE-4)
//  Detects active gaming applications, automatically snoozes
//  notifications, locks display brightness, and tracks sessions.
// ============================================================

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/ram_metrics.dart';
import 'system_monitor.dart';

// ── Known Game Signatures ─────────────────────────────────────
const Set<String> kKnownGameProcesses = {
  'steam',
  'steamwebhelper',
  'epicgameslauncher',
  'riotclientservices',
  'valorant',
  'leagueclient',
  'cs2',
  'csgo',
  'dota2',
  'minecraft',
  'minecraftlauncher',
  'javaw',
  'overwatch',
  'gta5',
  'gtav',
  'fortniteclient-win64-shipping',
  'genshinimpact',
  'r5apex',
  'destiny2',
  'rocketleague',
  'pubg',
  'tslgame',
  'cyberpunk2077',
  'eldenring',
  'witcher3',
  'fifa23',
  'fc24',
  'fc25',
  'forzahorizon5',
  'robloxplayerbeta',
  'unitycrashhandler64',
  'unrealengine',
  'battlenet',
  'ubisoftconnect',
  'upc',
  'origin',
  'eadesktop',
  'palworld',
  'hades',
  'hades2',
  'wukong',
  'b1',
  'starfield',
  'baldursgate3',
  'bg3',
  'helldivers2',
  'monsterhunter',
  'sekiro',
  'darksouls',
  'darksouls3',
  'godofwar',
  'spiderman',
  'rdr2',
  'tekken8',
  'streetfighter6',
  'mortalkombat1',
};

// ── Game Mode State ───────────────────────────────────────────
class GameModeState {
  final bool isGamingActive;
  final String activeGameName;
  final int? gamePid;
  final DateTime? sessionStartTime;
  final bool notificationsSnoozed;
  final bool brightnessLocked;
  final bool autoBoosterEnabled;

  const GameModeState({
    this.isGamingActive = false,
    this.activeGameName = '',
    this.gamePid,
    this.sessionStartTime,
    this.notificationsSnoozed = false,
    this.brightnessLocked = false,
    this.autoBoosterEnabled = true,
  });

  Duration get sessionDuration => sessionStartTime == null
      ? Duration.zero
      : DateTime.now().difference(sessionStartTime!);

  String get formattedDuration {
    final d = sessionDuration;
    final minutes = d.inMinutes;
    final seconds = d.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  GameModeState copyWith({
    bool? isGamingActive,
    String? activeGameName,
    int? gamePid,
    DateTime? sessionStartTime,
    bool? notificationsSnoozed,
    bool? brightnessLocked,
    bool? autoBoosterEnabled,
    bool clearSession = false,
  }) {
    return GameModeState(
      isGamingActive: isGamingActive ?? this.isGamingActive,
      activeGameName: clearSession ? '' : (activeGameName ?? this.activeGameName),
      gamePid: clearSession ? null : (gamePid ?? this.gamePid),
      sessionStartTime:
          clearSession ? null : (sessionStartTime ?? this.sessionStartTime),
      notificationsSnoozed:
          notificationsSnoozed ?? this.notificationsSnoozed,
      brightnessLocked: brightnessLocked ?? this.brightnessLocked,
      autoBoosterEnabled: autoBoosterEnabled ?? this.autoBoosterEnabled,
    );
  }
}

// ── Game Mode Notifier Provider ───────────────────────────────
final gameModeProvider =
    NotifierProvider<GameModeNotifier, GameModeState>(GameModeNotifier.new);

class GameModeNotifier extends Notifier<GameModeState> {
  static const MethodChannel _channel =
      MethodChannel('com.zari.app/system_monitor');

  // Dynamic game registry populated at runtime from disk scans & user preferences
  static final Set<String> _dynamicGameNames = {};

  Timer? _ticker;

  /// Registers dynamically discovered games from Steam, Epic, GOG, or hard drive directories
  static void registerDynamicGame(String gameName) {
    if (gameName.trim().isEmpty) return;
    final clean = gameName.trim().toLowerCase();
    _dynamicGameNames.add(clean);
    
    final noExe = clean.replaceAll('.exe', '').trim();
    if (noExe.isNotEmpty) {
      _dynamicGameNames.add(noExe);
      // Also register without spaces and symbols for fuzzy matching
      _dynamicGameNames.add(noExe.replaceAll(RegExp(r'[\s_\-\.]+'), ''));
    }
  }

  /// Returns true if a process is a known or dynamically discovered game
  static bool isGameProcess(ProcessInfo p) {
    final rawName = p.name.toLowerCase().replaceAll('.exe', '').trim();
    final displayName = p.displayName.toLowerCase().trim();
    final winTitle = (p.windowTitle ?? '').toLowerCase().trim();
    final stripped = rawName.replaceAll(RegExp(r'[\s_\-\.]+'), '');

    // 1. Direct match in static or dynamic database
    if (kKnownGameProcesses.contains(rawName) ||
        kKnownGameProcesses.contains(stripped) ||
        _dynamicGameNames.contains(rawName) ||
        _dynamicGameNames.contains(displayName) ||
        _dynamicGameNames.contains(stripped)) {
      return true;
    }

    // 2. Substring matching against dynamically discovered game titles
    for (final dg in _dynamicGameNames) {
      if (dg.length >= 3) {
        if (rawName.contains(dg) || displayName.contains(dg) || (winTitle.isNotEmpty && winTitle.contains(dg))) {
          return true;
        }
      }
    }

    // 3. Heuristic game engine / binary markers
    if (rawName.contains('-win64-shipping') ||
        rawName.contains('unrealengine') ||
        rawName.contains('unityplayer') ||
        rawName.endsWith('game') ||
        rawName.endsWith('_game')) {
      return true;
    }

    return false;
  }

  @override
  GameModeState build() {
    // Listen to running processes from systemMonitorProvider
    ref.listen(systemMonitorProvider, (previous, next) {
      if (state.autoBoosterEnabled) {
        _evaluateProcesses(next.processes);
      }
    });

    ref.onDispose(() {
      _ticker?.cancel();
    });

    return const GameModeState();
  }

  void toggleAutoBooster(bool enabled) {
    state = state.copyWith(autoBoosterEnabled: enabled);
    if (!enabled && state.isGamingActive) {
      _disengageBooster();
    }
  }

  void _evaluateProcesses(List<ProcessInfo> processes) {
    String? foundGame;
    int? foundPid;

    for (final p in processes) {
      if (isGameProcess(p)) {
        foundGame = p.displayName.isNotEmpty ? p.displayName : p.name;
        foundPid = p.pid;
        break;
      }
    }

    if (foundGame != null) {
      if (!state.isGamingActive) {
        _engageBooster(foundGame, foundPid);
      }
    } else {
      if (state.isGamingActive) {
        _disengageBooster();
      }
    }
  }

  Future<void> _engageBooster(String gameName, int? pid) async {
    debugPrint('[GameMode] 🎮 Game detected: $gameName. Engaging ZARI Game Booster!');
    try {
      await _channel.invokeMethod('setGamingBooster', true);
      await _channel.invokeMethod('showNativeToast', {
        'title': '🎮 Z.A.R.I. Game Booster Engaged',
        'message': '$gameName running. Brightness locked, sleep disabled & notifications snoozed.',
      });
    } catch (_) {}

    state = state.copyWith(
      isGamingActive: true,
      activeGameName: gameName,
      gamePid: pid,
      sessionStartTime: DateTime.now(),
      notificationsSnoozed: true,
      brightnessLocked: true,
    );

    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      state = state.copyWith(); // Re-trigger UI refresh for session timer
    });
  }

  Future<void> _disengageBooster() async {
    debugPrint('[GameMode] 🔄 Game session ended. Disengaging Game Booster.');
    _ticker?.cancel();
    _ticker = null;

    try {
      await _channel.invokeMethod('setGamingBooster', false);
    } catch (_) {}

    state = state.copyWith(
      isGamingActive: false,
      notificationsSnoozed: false,
      brightnessLocked: false,
      clearSession: true,
    );
  }
}
