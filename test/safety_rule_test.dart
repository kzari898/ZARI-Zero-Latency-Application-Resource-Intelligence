import 'package:flutter_test/flutter_test.dart';
import 'package:zari/services/system_monitor.dart';

void main() {
  SafetyReason r({double? temp, double? batt, double? ram}) =>
      safetyReasonFor(temp: temp, battery: batt, ram: ram, maxTemp: 75, minBattery: 20, maxRam: 80);

  test('RAM at or over the limit pauses, under it does not', () {
    expect(r(temp: 50, batt: 90, ram: 79.9), SafetyReason.none);
    expect(r(temp: 50, batt: 90, ram: 80), SafetyReason.ram);
    expect(r(temp: 50, batt: 90, ram: 95), SafetyReason.ram);
  });

  test('a missing reading never blocks', () {
    expect(r(), SafetyReason.none);
    expect(r(ram: 0), SafetyReason.none);
  });

  test('same order as the engine: temperature, battery, then RAM', () {
    expect(r(temp: 80, batt: 10, ram: 90), SafetyReason.temperature);
    expect(r(temp: 50, batt: 10, ram: 90), SafetyReason.battery);
  });
}
