// ============================================================
//  test/services/app_launcher_service_test.dart
//  Tests for AppLauncherService command resolution,
//  AppNameMatcher canonical aliases (Microsoft Store, Media Player, etc.),
//  and Pinned vs Blacklisted app mutual exclusivity.
// ============================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:zari/services/app_launcher_service.dart';
import 'package:zari/services/app_name_matcher.dart';

void main() {
  group('AppNameMatcher Store & Media Player Aliases', () {
    test('Matches Microsoft Store process names and friendly names', () {
      expect(AppNameMatcher.canonical('Microsoft Store'), 'microsoftstore');
      expect(AppNameMatcher.canonical('WinStore.App.exe'), 'microsoftstore');
      expect(AppNameMatcher.canonical('winstore.exe'), 'microsoftstore');
      expect(AppNameMatcher.canonical('Store'), 'microsoftstore');
      expect(AppNameMatcher.canonical('Windows Store'), 'microsoftstore');

      expect(AppNameMatcher.sameApp('Microsoft Store', 'WinStore.App.exe'), true);
      expect(AppNameMatcher.sameApp('Microsoft Store', 'Store'), true);
      expect(AppNameMatcher.sameApp('WinStore.App', 'Microsoft Store'), true);
    });

    test('Matches Media Player process names and friendly names', () {
      expect(AppNameMatcher.canonical('Media Player'), 'mediaplayer');
      expect(AppNameMatcher.canonical('Microsoft.Media.Player.exe'), 'mediaplayer');
      expect(AppNameMatcher.canonical('Windows Media Player'), 'mediaplayer');
      expect(AppNameMatcher.canonical('wmplayer.exe'), 'mediaplayer');
      expect(AppNameMatcher.canonical('Groove Music'), 'mediaplayer');

      expect(AppNameMatcher.sameApp('Media Player', 'Microsoft.Media.Player.exe'), true);
      expect(AppNameMatcher.sameApp('Media Player', 'wmplayer.exe'), true);
      expect(AppNameMatcher.sameApp('Media Player', 'Windows Media Player'), true);
      expect(AppNameMatcher.sameApp('Microsoft.Media.Player', 'Media Player'), true);
    });
  });

  group('AppLauncherService Launch Command Resolution', () {
    test('Resolves Microsoft Store to ms-windows-store: protocol', () {
      expect(AppLauncherService.resolveLaunchCommand('Microsoft Store'), 'ms-windows-store:');
      expect(AppLauncherService.resolveLaunchCommand('Store'), 'ms-windows-store:');
      expect(AppLauncherService.resolveLaunchCommand('WinStore.App'), 'ms-windows-store:');
      expect(AppLauncherService.resolveLaunchCommand('Windows Store'), 'ms-windows-store:');
    });

    test('Resolves Media Player to ms-media-player: protocol or wmplayer', () {
      expect(AppLauncherService.resolveLaunchCommand('Media Player'), 'ms-media-player:');
      expect(AppLauncherService.resolveLaunchCommand('Microsoft.Media.Player'), 'ms-media-player:');
      expect(AppLauncherService.resolveLaunchCommand('Windows Media Player'), 'ms-media-player:');
      expect(AppLauncherService.resolveLaunchCommand('Windows Media Player Legacy'), 'wmplayer');
      expect(AppLauncherService.resolveLaunchCommand('wmplayer'), 'wmplayer');
    });

    test('Resolves modern Windows UWP, Store, productivity, and game targets', () {
      expect(AppLauncherService.resolveLaunchCommand('Maps'), 'bingmaps:');
      expect(AppLauncherService.resolveLaunchCommand('Windows Maps'), 'bingmaps:');
      expect(AppLauncherService.resolveLaunchCommand('Mail'), 'outlookmail:');
      expect(AppLauncherService.resolveLaunchCommand('Calendar'), 'outlookcal:');
      expect(AppLauncherService.resolveLaunchCommand('Clock'), 'ms-clock:');
      expect(AppLauncherService.resolveLaunchCommand('News'), 'bingnews:');
      expect(AppLauncherService.resolveLaunchCommand('Microsoft To Do'), 'ms-todo:');
      expect(AppLauncherService.resolveLaunchCommand('To Do'), 'ms-todo:');
      expect(AppLauncherService.resolveLaunchCommand('Microsoft 365 Copilot'), 'ms-copilot:');
      expect(AppLauncherService.resolveLaunchCommand('Game Bar'), 'ms-gamebar:');
      expect(AppLauncherService.resolveLaunchCommand('Access'), 'msaccess');
      expect(AppLauncherService.resolveLaunchCommand('Combat Master'), 'steam://rungameid/2281730');
      expect(AppLauncherService.resolveLaunchCommand('OneDrive'), r'shell:AppsFolder\Microsoft.SkyDrive.Desktop');
      expect(AppLauncherService.resolveLaunchCommand('Intel Graphics Command Center'),
          r'shell:AppsFolder\AppUp.IntelGraphicsExperience_8j3eq9eme6ctt!App');
    });

    test('Dynamically registered launch targets take precedence', () {
      AppLauncherService.registerLaunchTarget('Gun', r'E:\Games\Gun\Gun.exe');
      expect(AppLauncherService.resolveLaunchCommand('Gun'), r'E:\Games\Gun\Gun.exe');
    });
  });

  group('Pinned & Blacklisted App Exclusivity Tests', () {
    test('Pinned and Blacklisted lists never overlap using AppNameMatcher', () {
      final pinned = ['Chrome', 'Code', 'Media Player'];
      final blacklisted = ['Spotify', 'Chrome.exe', 'Steam'];

      final effectivePinned = pinned
          .where((p) => !AppNameMatcher.anyMatch(blacklisted, p))
          .toList();
      final effectiveBlacklisted = blacklisted
          .where((b) => !AppNameMatcher.anyMatch(pinned, b))
          .toList();

      expect(effectivePinned.contains('Chrome'), false);
      expect(effectivePinned.contains('Code'), true);
      expect(effectivePinned.contains('Media Player'), true);

      expect(effectiveBlacklisted.contains('Chrome.exe'), false);
      expect(effectiveBlacklisted.contains('Spotify'), true);
      expect(effectiveBlacklisted.contains('Steam'), true);
    });
  });
}
