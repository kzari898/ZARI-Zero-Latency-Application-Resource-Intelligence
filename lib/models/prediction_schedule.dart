// ============================================================
//  models/prediction_schedule.dart
//  A single blocked time-range for the Prediction Scheduler.
// ============================================================

import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

class PredictionSchedule extends Equatable {
  final String     id;
  final int        dayOfWeek;   // 1 = Mon … 7 = Sun (matches DateTime.weekday)
  final TimeOfDay  startTime;
  final TimeOfDay  endTime;
  final bool       isEnabled;

  const PredictionSchedule({
    required this.id,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.isEnabled = true,
  });

  // ── DB serialisation ────────────────────────────────────────
  factory PredictionSchedule.fromMap(Map<String, dynamic> m) =>
      PredictionSchedule(
        id: m['id'] as String,
        dayOfWeek: m['day_of_week'] as int,
        startTime: TimeOfDay(
          hour: m['start_hour'] as int,
          minute: m['start_minute'] as int,
        ),
        endTime: TimeOfDay(
          hour: m['end_hour'] as int,
          minute: m['end_minute'] as int,
        ),
        isEnabled: (m['is_enabled'] as int? ?? 1) == 1,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'day_of_week': dayOfWeek,
        'start_hour': startTime.hour,
        'start_minute': startTime.minute,
        'end_hour': endTime.hour,
        'end_minute': endTime.minute,
        'is_enabled': isEnabled ? 1 : 0,
      };

  PredictionSchedule copyWith({
    String? id,
    int? dayOfWeek,
    TimeOfDay? startTime,
    TimeOfDay? endTime,
    bool? isEnabled,
  }) =>
      PredictionSchedule(
        id: id ?? this.id,
        dayOfWeek: dayOfWeek ?? this.dayOfWeek,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        isEnabled: isEnabled ?? this.isEnabled,
      );

  // ── Helpers ─────────────────────────────────────────────────
  /// Returns true if [now] falls inside this range. An overnight range
  /// (22:00 to 06:00) runs from its start on [dayOfWeek] to its end the next day,
  /// the same rule the engine uses (ScheduleRule.Blocks).
  bool isActiveNow(DateTime now) {
    if (!isEnabled) return false;
    final nowMinutes = now.hour * 60 + now.minute;
    if (!crossesMidnight) {
      return now.weekday == dayOfWeek && nowMinutes >= startMinutes && nowMinutes < endMinutes;
    }
    return (now.weekday == dayOfWeek && nowMinutes >= startMinutes) ||
        (now.weekday == dayOfWeek % 7 + 1 && nowMinutes < endMinutes);
  }

  int get startMinutes => startTime.hour * 60 + startTime.minute;
  int get endMinutes => endTime.hour * 60 + endTime.minute;
  bool get crossesMidnight => startMinutes > endMinutes;

  /// Length of the window in minutes (overnight windows wrap into the next day).
  int get durationMinutes => (endMinutes - startMinutes) % 1440;

  String get dayName => const [
    '', 'Monday', 'Tuesday', 'Wednesday',
    'Thursday', 'Friday', 'Saturday', 'Sunday',
  ][dayOfWeek];

  String get timeRangeLabel =>
      '${_fmt(startTime)} – ${_fmt(endTime)}';

  static String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  List<Object?> get props => [id, dayOfWeek, startTime, endTime, isEnabled];
}
