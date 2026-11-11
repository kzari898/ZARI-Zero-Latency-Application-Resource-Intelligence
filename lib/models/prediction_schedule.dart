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
  /// Returns true if [now] falls inside this range (including overnight intervals).
  bool isActiveNow(DateTime now) {
    if (!isEnabled) return false;
    if (now.weekday != dayOfWeek) return false;
    final nowMinutes   = now.hour * 60 + now.minute;
    final startMinutes = startTime.hour * 60 + startTime.minute;
    final endMinutes   = endTime.hour * 60 + endTime.minute;

    if (startMinutes <= endMinutes) {
      return nowMinutes >= startMinutes && nowMinutes < endMinutes;
    } else {
      // Crosses midnight (e.g. 22:00 to 06:00)
      return nowMinutes >= startMinutes || nowMinutes < endMinutes;
    }
  }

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
