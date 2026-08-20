import 'package:flutter_test/flutter_test.dart';
import 'package:zari/models/context_snapshot.dart';
import 'package:zari/models/ram_metrics.dart';

void main() {
  group('ContextSnapshot CSV Parser', () {
    test('parses standard telemetry CSV line properly', () {
      const csvLine = '795bb0eb-8f43-448f-8898-10029b47e452,background,4e95fc88-ebbe-4977-8c38-89c02ff4a6fa,2026-08-09T22:15:37.073,22,6,1,1,Ghani Int,-51,0,1,9,100.0,1,45.5,63.1,12.5,19.8,"Code|explorer|idle",3';

      final snap = ContextSnapshot.fromCsvRow(csvLine);
      expect(snap, isNotNull);
      expect(snap!.id, equals('795bb0eb-8f43-448f-8898-10029b47e452'));
      expect(snap.userId, equals('background'));
      expect(snap.loginSessionId, equals('4e95fc88-ebbe-4977-8c38-89c02ff4a6fa'));
      expect(snap.hourOfDay, equals(22));
      expect(snap.dayOfWeek, equals(6));
      expect(snap.isWeekend, isTrue);
      expect(snap.wifiConnected, isTrue);
      expect(snap.wifiSsid, equals('Ghani Int'));
      expect(snap.wifiSignalDbm, equals(-51));
      expect(snap.isOfficeNetwork, isFalse);
      expect(snap.bluetoothEnabled, isTrue);
      expect(snap.bluetoothDeviceCount, equals(9));
      expect(snap.cpuTemperatureCelsius, equals(45.5));
      expect(snap.ramUsagePercent, equals(63.1));
      expect(snap.ramUsedGb, equals(12.5));
      expect(snap.ramTotalGb, equals(19.8));
      expect(snap.isCharging, isTrue);
      expect(snap.batteryPercent, equals(100.0));
      expect(snap.foregroundApps, equals(['VS Code', 'File Explorer', 'Idle']));
      expect(snap.foregroundAppCount, equals(3));
    });

    test('parses legacy CSV rows with raw msedgewebview2 and studio64 to friendly names', () {
      const csvLine = '795bb0eb-8f43-448f-8898-10029b47e452,background,sess-1,2026-08-09T22:15:37.073,22,6,1,1,Ghani Int,-51,0,1,9,100.0,1,45.5,63.1,12.5,19.8,"Msedgewebview2|msedgewebview2|studio64",3';
      final snap = ContextSnapshot.fromCsvRow(csvLine);
      expect(snap, isNotNull);
      expect(snap!.foregroundApps, equals(['Edge WebView', 'Edge WebView', 'Android Studio']));
    });

    test('sanitizes pipe characters when writing CSV rows', () {
      final snap = ContextSnapshot(
        id: 'test-123',
        userId: 'live',
        loginSessionId: 'sess-1',
        capturedAt: DateTime(2026, 8, 10, 14, 30),
        hourOfDay: 14,
        dayOfWeek: 1,
        isWeekend: false,
        wifiConnected: true,
        wifiSsid: 'Home',
        wifiSignalDbm: -60,
        isOfficeNetwork: false,
        bluetoothEnabled: true,
        bluetoothDeviceCount: 2,
        batteryPercent: 85.0,
        isCharging: false,
        cpuTemperatureCelsius: 42.0,
        ramUsagePercent: 50.0,
        ramUsedGb: 8.0,
        ramTotalGb: 16.0,
        foregroundApps: const ['Song Title | Artist - YouTube', 'Android Studio'],
        foregroundAppCount: 2,
        syncedToCloud: false,
      );

      final csv = snap.toCsvRow();
      expect(csv, contains('Song Title - Artist - YouTube|Android Studio'));
    });
  });

  group('ProcessInfo Friendly Naming & System Filtering', () {
    test('maps studio64, msedgewebview2, and other executables to friendly names', () {
      expect(ProcessInfo.getFriendlyName('studio64'), equals('Android Studio'));
      expect(ProcessInfo.getFriendlyName('studio64.exe'), equals('Android Studio'));
      expect(ProcessInfo.getFriendlyName('studio'), equals('Android Studio'));
      expect(ProcessInfo.getFriendlyName('androidstudio'), equals('Android Studio'));
      expect(ProcessInfo.getFriendlyName('msedgewebview2'), equals('Edge WebView'));
      expect(ProcessInfo.getFriendlyName('Msedgewebview2'), equals('Edge WebView'));
      expect(ProcessInfo.getFriendlyName('msedgewebview2.exe'), equals('Edge WebView'));
      expect(ProcessInfo.getFriendlyName('webview2'), equals('Edge WebView'));
      expect(ProcessInfo.getFriendlyName('msedge.exe'), equals('Edge'));
      expect(ProcessInfo.getFriendlyName('code.exe'), equals('VS Code'));
      expect(ProcessInfo.getFriendlyName('idea64.exe'), equals('IntelliJ IDEA'));
      expect(ProcessInfo.getFriendlyName('unity.exe'), equals('Unity Editor'));
      expect(ProcessInfo.getFriendlyName('pycharm64.exe'), equals('PyCharm'));
      expect(ProcessInfo.getFriendlyName('dbeaver.exe'), equals('DBeaver'));
    });

    test('dynamically formats unknown executables and architectures intelligently', () {
      expect(ProcessInfo.getFriendlyName('cool_game_x64.exe'), equals('Cool Game'));
      expect(ProcessInfo.getFriendlyName('MySpecialTool.exe'), equals('My Special Tool'));
      expect(ProcessInfo.getFriendlyName('simple_text_editor'), equals('Simple Text Editor'));
    });

    test('supports runtime dynamic friendly name registration', () {
      ProcessInfo.registerDynamicFriendlyName('customlauncher64.exe', 'Awesome Game Launcher');
      expect(ProcessInfo.getFriendlyName('customlauncher64'), equals('Awesome Game Launcher'));
      expect(ProcessInfo.getFriendlyName('customlauncher64.exe'), equals('Awesome Game Launcher'));
    });

    test('correctly identifies Windows internal and host processes', () {
      expect(ProcessInfo.isSystemProcess('Program Manager'), isTrue);
      expect(ProcessInfo.isSystemProcess('Windows Input Experience'), isTrue);
      expect(ProcessInfo.isSystemProcess('TextInputHost.exe'), isTrue);
      expect(ProcessInfo.isSystemProcess('ApplicationFrameHost.exe'), isTrue);
      expect(ProcessInfo.isSystemProcess('SearchHost.exe'), isTrue);
      expect(ProcessInfo.isSystemProcess('studio64.exe'), isFalse);
      expect(ProcessInfo.isSystemProcess('msedge.exe'), isFalse);
      expect(ProcessInfo.isSystemProcess('msedgewebview2.exe'), isFalse);
    });
  });
}
