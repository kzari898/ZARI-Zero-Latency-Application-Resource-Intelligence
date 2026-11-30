import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zari/models/prediction_schedule.dart';

void main() {
  // Sunday 22:00 -> 07:00: same rule as the engine's ScheduleRule.Blocks.
  const night = PredictionSchedule(
    id: 'n', dayOfWeek: 7,
    startTime: TimeOfDay(hour: 22, minute: 0), endTime: TimeOfDay(hour: 7, minute: 0),
  );

  test('overnight window runs from its day into the next morning', () {
    expect(night.isActiveNow(DateTime(2026, 11, 29, 23)), isTrue);      // Sunday 23:00
    expect(night.isActiveNow(DateTime(2026, 11, 30, 6, 59)), isTrue);   // Monday 06:59
    expect(night.isActiveNow(DateTime(2026, 11, 30, 7)), isFalse);      // end is exclusive
    expect(night.isActiveNow(DateTime(2026, 11, 29, 3)), isFalse);      // Sunday early morning
    expect(night.durationMinutes, 9 * 60);
    expect(night.copyWith(isEnabled: false).isActiveNow(DateTime(2026, 11, 29, 23)), isFalse);
  });

  test('same-day window stays on its day', () {
    final day = night.copyWith(startTime: const TimeOfDay(hour: 9, minute: 0), endTime: const TimeOfDay(hour: 11, minute: 0));
    expect(day.isActiveNow(DateTime(2026, 11, 29, 10)), isTrue);
    expect(day.isActiveNow(DateTime(2026, 11, 30, 10)), isFalse);
    expect(day.durationMinutes, 120);
  });
}
