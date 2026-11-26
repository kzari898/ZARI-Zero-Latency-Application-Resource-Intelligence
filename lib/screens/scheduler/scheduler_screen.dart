// ============================================================
//  screens/scheduler/scheduler_screen.dart
//  Module 11 – Prediction Scheduling Manager
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/app_icon.dart';
import '../../core/constants/glass_constants.dart';
import '../../models/prediction_schedule.dart';
import '../../services/schedule_service.dart';
import '../../services/sqlite_service.dart';
import '../../widgets/clock_widget.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';
import '../../core/motion/motion.dart';

class SchedulerScreen extends ConsumerStatefulWidget {
  const SchedulerScreen({super.key});

  @override
  ConsumerState<SchedulerScreen> createState() => _SchedulerScreenState();
}

class _SchedulerScreenState extends ConsumerState<SchedulerScreen> {

  int        _selectedDay  = DateTime.now().weekday;
  TimeOfDay  _startTime    = const TimeOfDay(hour: 22, minute: 0);
  TimeOfDay  _endTime      = const TimeOfDay(hour: 23, minute: 0);
  String?    _validationError;
  ClockStyle _clockStyle   = ClockStyle.analog;  // persisted in SQLite

  static const _clockStyleKey = 'scheduler_clock_style';

  @override
  void initState() {
    super.initState();
    _loadClockStyle();
  }

  Future<void> _loadClockStyle() async {
    final val = await DatabaseHelper.instance.getSetting(_clockStyleKey);
    if (val != null && mounted) {
      final idx = int.tryParse(val) ?? 0;
      setState(() => _clockStyle = ClockStyle.values[idx.clamp(0, ClockStyle.values.length - 1)]);
    }
  }

  Future<void> _saveClockStyle(ClockStyle style) async {
    await DatabaseHelper.instance.setSetting(
        _clockStyleKey, ClockStyle.values.indexOf(style).toString());
  }

  static const _dayNames = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _dayFull  = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  String _fmtTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickStart() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
      builder: (ctx, child) => _adaptiveTimePicker(ctx, child),
    );
    if (picked != null) setState(() { _startTime = picked; _validationError = null; });
  }

  Future<void> _pickEnd() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime,
      builder: (ctx, child) => _adaptiveTimePicker(ctx, child),
    );
    if (picked != null) setState(() { _endTime = picked; _validationError = null; });
  }

  Widget _adaptiveTimePicker(BuildContext ctx, Widget? child) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    return Theme(
      data: Theme.of(ctx).copyWith(
        colorScheme: isDark
            ? const ColorScheme.dark(
                primary: GlassConstants.neonCyan,
                onPrimary: Color(0xFF08090B),
                surface: Color(0xFF000000),
                onSurface: Color(0xFFF2F2F2),
              )
            : const ColorScheme.light(
                primary: GlassConstants.neonCyan,
                onPrimary: Colors.white,
                surface: Colors.white,
                onSurface: GlassConstants.textPrimary,
              ),
      ),
      child: child!,
    );
  }

  Future<void> _addSchedule() async {
    final notifier = ref.read(scheduleProvider.notifier);
    final error = notifier.validate(
      dayOfWeek: _selectedDay,
      start: _startTime,
      end: _endTime,
    );
    if (error != null) {
      setState(() => _validationError = error);
      return;
    }
    await notifier.addSchedule(
      dayOfWeek: _selectedDay,
      startTime: _startTime,
      endTime: _endTime,
    );
    setState(() => _validationError = null);
    if (mounted) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: isDark ? const Color(0xFF0E211C) : GlassConstants.greenFill,
          content: Text(
            'Schedule added for ${_dayFull[_selectedDay]} ${_fmtTime(_startTime)}–${_fmtTime(_endTime)}',
            style: const TextStyle(color: GlassConstants.neonGreen),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedules = ref.watch(scheduleProvider);
    final theme     = Theme.of(context);
    final isDark    = theme.brightness == Brightness.dark;
    final isBlocked = ref.read(scheduleProvider.notifier).isBlockedNow();

    final active = schedules.where((s) => s.isEnabled).length;
    return PageScaffold(
      id: 'scheduler',
      header: PageHeader(
        eyebrow: 'Intelligence',
        title: 'Prediction scheduler',
        subtitle: schedules.isEmpty
            ? 'Block prediction and preloading during set hours, like meetings or gaming.'
            : '$active of ${schedules.length} quiet windows on · prediction pauses inside them',
        actions: [
          // Live status
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isBlocked
                  ? (isDark ? const Color(0xFF171717) : GlassConstants.violetFill)
                  : (isDark ? const Color(0xFF0E211C) : GlassConstants.greenFill),
              borderRadius: GlassConstants.pillRadius,
              border: Border.all(
                color: isBlocked ? GlassConstants.borderPrimary : GlassConstants.borderSuccess,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isBlocked ? Icons.pause_circle_rounded : Icons.play_circle_rounded,
                  size: 15,
                  color: isBlocked ? GlassConstants.neonViolet : GlassConstants.neonGreen,
                ),
                const SizedBox(width: 8),
                Text(
                  isBlocked ? 'Paused now' : 'Predicting now',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isBlocked ? GlassConstants.neonViolet : GlassConstants.neonGreen,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      sections: [
        SplitRow(
          flex: const [4, 7],
          breakpoint: 900,
          children: [
            _AddSchedulePanel(
              clockStyle: _clockStyle,
              onClockStyleChanged: (s) {
                setState(() => _clockStyle = s);
                _saveClockStyle(s);
              },
              selectedDay: _selectedDay,
              startTime: _startTime,
              endTime: _endTime,
              validationError: _validationError,
              dayNames: _dayNames,
              onDaySelected: (d) => setState(() { _selectedDay = d; _validationError = null; }),
              onPickStart: _pickStart,
              onPickEnd: _pickEnd,
              onAdd: _addSchedule,
              fmtTime: _fmtTime,
            ),
            _ScheduleList(
              schedules: schedules,
              dayFull: _dayFull,
              onDelete: (id) async {
                await ref.read(scheduleProvider.notifier).deleteSchedule(id);
              },
              onToggle: (s) async {
                await ref.read(scheduleProvider.notifier).toggleEnabled(s);
              },
            ),
          ],
        ),
      ],
    );
  }
}

// ── Add schedule panel ────────────────────────────────────────
class _AddSchedulePanel extends StatelessWidget {
  final ClockStyle clockStyle;
  final ValueChanged<ClockStyle> onClockStyleChanged;
  final int        selectedDay;
  final TimeOfDay  startTime;
  final TimeOfDay  endTime;
  final String?    validationError;
  final List<String> dayNames;
  final ValueChanged<int> onDaySelected;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;
  final VoidCallback onAdd;
  final String Function(TimeOfDay) fmtTime;

  const _AddSchedulePanel({
    required this.clockStyle,
    required this.onClockStyleChanged,
    required this.selectedDay,
    required this.startTime,
    required this.endTime,
    required this.validationError,
    required this.dayNames,
    required this.onDaySelected,
    required this.onPickStart,
    required this.onPickEnd,
    required this.onAdd,
    required this.fmtTime,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Clock display ────────────────────────
          ClockWidget(style: clockStyle),
          const SizedBox(height: 8),
          ClockStyleSelector(
            selected: clockStyle,
            onChanged: onClockStyleChanged,
          ),
          const Divider(height: 28),

          Text('Add blocked window', style: theme.textTheme.labelMedium),
          const SizedBox(height: 20),

          // Day selector
          Text('DAY OF WEEK', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6, runSpacing: 6,
            children: List.generate(7, (i) {
              final day     = i + 1;
              final isSelected = day == selectedDay;
              return GestureDetector(
                onTap: () => onDaySelected(day),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? (isDark ? GlassConstants.neonCyan.withValues(alpha: 0.15) : GlassConstants.cyanFill)
                        : (isDark ? const Color(0xFF0D0D0D) : GlassConstants.cardBackground),
                    borderRadius: GlassConstants.pillRadius,
                    border: Border.all(
                      color: isSelected
                          ? GlassConstants.borderPrimary
                          : (isDark ? const Color(0xFF222222) : GlassConstants.borderWeak),
                    ),
                  ),
                  child: Text(
                    dayNames[day],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                      color: isSelected ? GlassConstants.neonCyan : (isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 20),

          // Time pickers
          Text('START TIME', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          _TimePicker(time: startTime, fmtTime: fmtTime, onTap: onPickStart),
          const SizedBox(height: 16),

          Text('END TIME', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          _TimePicker(time: endTime, fmtTime: fmtTime, onTap: onPickEnd),
          const SizedBox(height: 16),

          // Validation error
          if (validationError != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF241214) : GlassConstants.redFill,
                borderRadius: GlassConstants.smallRadius,
                border: Border.all(color: GlassConstants.borderDanger),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_rounded, size: 14, color: GlassConstants.neonRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      validationError!,
                      style: const TextStyle(fontSize: 11, color: GlassConstants.neonRed),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Add button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('ADD SCHEDULE'),
            ),
          ),

          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0D0D0D) : GlassConstants.violetFill,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: isDark ? const Color(0xFF222222) : GlassConstants.borderPrimary),
            ),
            child: const Text(
              'During blocked windows, AI prediction and app preloading are paused. Safety monitoring stays active.',
              style: TextStyle(fontSize: 10, color: GlassConstants.neonViolet),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Time picker row ───────────────────────────────────────────
class _TimePicker extends StatelessWidget {
  final TimeOfDay time;
  final String Function(TimeOfDay) fmtTime;
  final VoidCallback onTap;
  const _TimePicker({required this.time, required this.fmtTime, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF000000) : GlassConstants.inputBackground,
          borderRadius: GlassConstants.smallRadius,
          border: Border.all(color: isDark ? const Color(0xFF222222) : GlassConstants.borderMedium),
        ),
        child: Row(
          children: [
            const Icon(Icons.access_time_rounded, size: 16, color: GlassConstants.neonCyan),
            const SizedBox(width: 12),
            Text(
              fmtTime(time),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: GlassConstants.neonCyan,
                letterSpacing: 2,
              ),
            ),
            const Spacer(),
            Icon(Icons.edit_rounded, size: 14, color: isDark ? const Color(0xFF9C9C9C) : Colors.grey),
          ],
        ),
      ),
    );
  }
}

// ── Schedule list ─────────────────────────────────────────────
class _ScheduleList extends StatelessWidget {
  final List<PredictionSchedule> schedules;
  final List<String>             dayFull;
  final Future<void> Function(String)              onDelete;
  final Future<void> Function(PredictionSchedule)  onToggle;

  const _ScheduleList({
    required this.schedules,
    required this.dayFull,
    required this.onDelete,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (schedules.isEmpty) {
      return GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyMark(Icons.event_available_rounded),
              const SizedBox(height: 20),
              Text('No quiet windows yet', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text('Add one with the panel: pick a day and a time range.', style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    // Group by day
    final Map<int, List<PredictionSchedule>> byDay = {};
    for (final s in schedules) {
      byDay.putIfAbsent(s.dayOfWeek, () => []).add(s);
    }
    final sortedDays = byDay.keys.toList()..sort();

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Scheduled blocks', style: theme.textTheme.labelMedium),
              AnimatedNumber(
                '${schedules.length} RULE${schedules.length == 1 ? '' : 'S'}',
                duration: Motion.chart,
                style: const TextStyle(fontSize: 10, color: GlassConstants.neonViolet),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...List.generate(sortedDays.length, (idx) {
                final day      = sortedDays[idx];
                final dayItems = byDay[day]!;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        dayFull[day].toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                          color: isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted,
                        ),
                      ),
                    ),
                    // A rule slides in once: on the first open, or when it is added.
                    ...dayItems.map((s) => Entrance(
                          id: 'rule:${s.id}',
                          child: _ScheduleRow(
                            schedule: s,
                            onDelete: () => onDelete(s.id),
                            onToggle: () => onToggle(s),
                          ),
                        )),
                    if (idx < sortedDays.length - 1) const Divider(height: 20),
                  ],
                );
          }),
        ],
      ),
    );
  }
}

// ── Schedule row ──────────────────────────────────────────────
class _ScheduleRow extends StatefulWidget {
  final PredictionSchedule     schedule;
  final VoidCallback           onDelete;
  final VoidCallback           onToggle;
  const _ScheduleRow({required this.schedule, required this.onDelete, required this.onToggle});
  @override
  State<_ScheduleRow> createState() => _ScheduleRowState();
}

class _ScheduleRowState extends State<_ScheduleRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final s       = widget.schedule;
    final enabled = s.isEnabled;
    final now     = DateTime.now();
    final active  = s.isActiveNow(now);
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final accent  = active ? GlassConstants.neonViolet : (enabled ? GlassConstants.neonCyan : (isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted));

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: active
              ? (isDark ? const Color(0xFF171717) : GlassConstants.violetFill)
              : (_hovered ? (isDark ? Colors.white.withValues(alpha: 0.04) : GlassConstants.cardBackground) : Colors.transparent),
          borderRadius: GlassConstants.smallRadius,
          border: Border.all(
            color: active
                ? GlassConstants.borderPrimary
                : (_hovered
                    ? (isDark ? const Color(0xFF3A3D6A) : GlassConstants.borderMedium)
                    : (isDark ? const Color(0xFF222222) : GlassConstants.borderWeak)),
          ),
        ),
        child: Row(
          children: [
            // Time range
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: enabled
                    ? (isDark ? GlassConstants.neonCyan.withValues(alpha: 0.15) : GlassConstants.cyanFill)
                    : (isDark ? const Color(0xFF0D0D0D) : GlassConstants.cardBackground),
                borderRadius: GlassConstants.pillRadius,
              ),
              child: Text(
                s.timeRangeLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Active badge
            if (active)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF171717) : GlassConstants.violetFill,
                  borderRadius: GlassConstants.pillRadius,
                  border: Border.all(color: GlassConstants.borderPrimary),
                ),
                child: const Text('ACTIVE NOW', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1, color: GlassConstants.neonViolet)),
              ),

            const Spacer(),

            // Enable toggle
            GestureDetector(
              onTap: widget.onToggle,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: enabled
                      ? (isDark ? GlassConstants.neonCyan.withValues(alpha: 0.15) : GlassConstants.cyanFill)
                      : (isDark ? const Color(0xFF0D0D0D) : GlassConstants.cardBackground),
                  borderRadius: GlassConstants.pillRadius,
                  border: Border.all(
                    color: enabled
                        ? GlassConstants.borderPrimary
                        : (isDark ? const Color(0xFF222222) : GlassConstants.borderWeak),
                  ),
                ),
                child: Text(
                  enabled ? 'ON' : 'OFF',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: enabled ? GlassConstants.neonCyan : (isDark ? const Color(0xFF9C9C9C) : GlassConstants.textMuted),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Delete
            AnimatedOpacity(
              opacity: _hovered ? 1.0 : 0.3,
              duration: const Duration(milliseconds: 150),
              child: IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 16, color: GlassConstants.neonRed),
                onPressed: widget.onDelete,
                style: IconButton.styleFrom(
                  backgroundColor: isDark ? const Color(0xFF241214) : GlassConstants.redFill,
                  padding: const EdgeInsets.all(4),
                ),
                tooltip: 'Delete schedule',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
