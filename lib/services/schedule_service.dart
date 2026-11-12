// ============================================================
//  services/schedule_service.dart
//  Prediction Scheduling Manager – Module 11
//  CRUD for PredictionSchedule rows + isBlockedNow() check.
// ============================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/material.dart';

import '../models/prediction_schedule.dart';
import 'app_prefs_service.dart';
import 'sqlite_service.dart';

// ── Provider ──────────────────────────────────────────────────
final scheduleProvider =
    NotifierProvider<ScheduleNotifier, List<PredictionSchedule>>(
  ScheduleNotifier.new,
);

// ── Notifier ──────────────────────────────────────────────────
class ScheduleNotifier extends Notifier<List<PredictionSchedule>> {
  @override
  List<PredictionSchedule> build() {
    // Schedules also pause the background engine (zari_settings.json).
    listenSelf((_, __) => AppPrefsNotifier.republish());
    _loadAll();
    return [];
  }

  Future<void> _loadAll() async {
    final rows = await DatabaseHelper.instance.getAllSchedules();
    state = rows;
  }

  // ── CRUD ────────────────────────────────────────────────────
  Future<void> addSchedule({
    required int       dayOfWeek,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
  }) async {
    final schedule = PredictionSchedule(
      id: const Uuid().v4(),
      dayOfWeek: dayOfWeek,
      startTime: startTime,
      endTime: endTime,
    );
    await DatabaseHelper.instance.insertSchedule(schedule);
    await _loadAll();
  }

  Future<void> deleteSchedule(String id) async {
    await DatabaseHelper.instance.deleteSchedule(id);
    state = state.where((s) => s.id != id).toList();
  }

  Future<void> toggleEnabled(PredictionSchedule schedule) async {
    final updated = schedule.copyWith(isEnabled: !schedule.isEnabled);
    await DatabaseHelper.instance.updateSchedule(updated);
    state = state.map((s) => s.id == updated.id ? updated : s).toList();
  }

  // ── Blocking check ──────────────────────────────────────────
  /// Returns true if the current time falls inside ANY enabled schedule.
  bool isBlockedNow() {
    final now = DateTime.now();
    return state.any((s) => s.isActiveNow(now));
  }

  /// Schedules for a specific weekday (1–7).
  List<PredictionSchedule> forDay(int dayOfWeek) =>
      state.where((s) => s.dayOfWeek == dayOfWeek).toList()
        ..sort((a, b) {
          final aMin = a.startTime.hour * 60 + a.startTime.minute;
          final bMin = b.startTime.hour * 60 + b.startTime.minute;
          return aMin.compareTo(bMin);
        });

  /// Validates that [start] != [end] and doesn't conflict identical intervals
  /// for the given day (ignoring [excludeId] if editing).
  String? validate({
    required int       dayOfWeek,
    required TimeOfDay start,
    required TimeOfDay end,
    String?            excludeId,
  }) {
    final startMin = start.hour * 60 + start.minute;
    final endMin   = end.hour * 60 + end.minute;

    if (endMin == startMin) {
      return 'Start time and end time cannot be identical.';
    }

    final existing = state
        .where((s) => s.dayOfWeek == dayOfWeek && s.id != excludeId)
        .toList();

    for (final s in existing) {
      final sStart = s.startTime.hour * 60 + s.startTime.minute;
      final sEnd   = s.endTime.hour * 60 + s.endTime.minute;
      // Overlap check for standard ranges
      if (startMin == sStart && endMin == sEnd) {
        return 'Identical schedule already exists for this day.';
      }
    }
    return null; // valid
  }
}
