// ============================================================
//  screens/scheduler/scheduler_screen.dart
//  Module 11 – Prediction Scheduling Manager
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/glass_constants.dart';
import '../../models/prediction_schedule.dart';
import '../../services/schedule_service.dart';
import '../../services/sqlite_service.dart';
import '../../widgets/clock_widget.dart';
import '../../widgets/glass_card.dart';

class SchedulerScreen extends ConsumerStatefulWidget {
  const SchedulerScreen({super.key});

  @override
  ConsumerState<SchedulerScreen> createState() => _SchedulerScreenState();
}

class _SchedulerScreenState extends ConsumerState<SchedulerScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;

  int        _selectedDay  = DateTime.now().weekday;
  TimeOfDay  _startTime    = const TimeOfDay(hour: 22, minute: 0);
  TimeOfDay  _endTime      = const TimeOfDay(hour: 23, minute: 0);
  String?    _validationError;
  ClockStyle _clockStyle   = ClockStyle.analog;  // persisted in SQLite

  static const _clockStyleKey = 'scheduler_clock_style';

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..forward();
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

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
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
                onPrimary: Color(0xFF06070F),
                surface: Color(0xFF0D0E1A),
                onSurface: Color(0xFFE8EAFF),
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
          backgroundColor: isDark ? const Color(0xFF132A24) : GlassConstants.greenFill,
          content: Text(
            'Schedule added for ${_dayFull[_selectedDay]} ${_fmtTime(_startTime)}–${_fmtTime(_endTime)}',
            style: const TextStyle(fontFamily: 'JetBrainsMono', color: GlassConstants.neonGreen),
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

    return FadeTransition(
      opacity: CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ─────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Removed Module Label
                    const SizedBox(height: 4),
                    Text('PREDICTION SCHEDULER',
                        style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5)),
                  ],
                ),
                // Live status badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isBlocked
                        ? (isDark ? const Color(0xFF1E2140) : GlassConstants.violetFill)
                        : (isDark ? const Color(0xFF132A24) : GlassConstants.greenFill),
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
                        size: 14,
                        color: isBlocked ? GlassConstants.neonViolet : GlassConstants.neonGreen,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isBlocked ? 'PAUSED NOW' : 'AI ACTIVE',
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: isBlocked ? GlassConstants.neonViolet : GlassConstants.neonGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),

            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Add schedule panel ─────────────────────
                  SizedBox(
                    width: 320,
                    child: _AddSchedulePanel(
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
                  ),
                  const SizedBox(width: 20),

                  // ── Schedule list ──────────────────────────
                  Expanded(
                    child: _ScheduleList(
                      schedules: schedules,
                      dayFull: _dayFull,
                      onDelete: (id) async {
                        await ref.read(scheduleProvider.notifier).deleteSchedule(id);
                      },
                      onToggle: (s) async {
                        await ref.read(scheduleProvider.notifier).toggleEnabled(s);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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

          Text('ADD BLOCKED WINDOW', style: theme.textTheme.labelSmall),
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
                        : (isDark ? const Color(0xFF14162A) : GlassConstants.cardBackground),
                    borderRadius: GlassConstants.pillRadius,
                    border: Border.all(
                      color: isSelected
                          ? GlassConstants.borderPrimary
                          : (isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak),
                    ),
                  ),
                  child: Text(
                    dayNames[day],
                    style: TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                      color: isSelected ? GlassConstants.neonCyan : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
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
                color: isDark ? const Color(0xFF28141D) : GlassConstants.redFill,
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
                      style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: GlassConstants.neonRed),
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
              color: isDark ? const Color(0xFF14162A) : GlassConstants.violetFill,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderPrimary),
            ),
            child: const Text(
              'During blocked windows, AI prediction and app preloading are paused. Safety monitoring stays active.',
              style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: GlassConstants.neonViolet),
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
          color: isDark ? const Color(0xFF0D0E1A) : GlassConstants.inputBackground,
          borderRadius: GlassConstants.smallRadius,
          border: Border.all(color: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderMedium),
        ),
        child: Row(
          children: [
            const Icon(Icons.access_time_rounded, size: 16, color: GlassConstants.neonCyan),
            const SizedBox(width: 12),
            Text(
              fmtTime(time),
              style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: GlassConstants.neonCyan,
                letterSpacing: 2,
              ),
            ),
            const Spacer(),
            Icon(Icons.edit_rounded, size: 14, color: isDark ? const Color(0xFF6B6F9A) : Colors.grey),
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
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.schedule_rounded, size: 56, color: GlassConstants.neonViolet),
              const SizedBox(height: 20),
              Text('NO SCHEDULES YET', style: theme.textTheme.labelLarge?.copyWith(color: GlassConstants.neonViolet)),
              const SizedBox(height: 8),
              Text('Add a blocked window using the panel on the left.', style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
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
              Text('SCHEDULED BLOCKS', style: theme.textTheme.labelSmall),
              Text(
                '${schedules.length} RULE${schedules.length == 1 ? '' : 'S'}',
                style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: GlassConstants.neonViolet),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              itemCount: sortedDays.length,
              itemBuilder: (_, idx) {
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
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 2,
                          color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
                        ),
                      ),
                    ),
                    ...dayItems.map((s) => _ScheduleRow(
                          schedule: s,
                          onDelete: () => onDelete(s.id),
                          onToggle: () => onToggle(s),
                        )),
                    const Divider(height: 20),
                  ],
                );
              },
            ),
          ),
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
    final accent  = active ? GlassConstants.neonViolet : (enabled ? GlassConstants.neonCyan : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted));

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit:  (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: active
              ? (isDark ? const Color(0xFF1E2140) : GlassConstants.violetFill)
              : (_hovered ? (isDark ? Colors.white.withValues(alpha: 0.04) : GlassConstants.cardBackground) : Colors.transparent),
          borderRadius: GlassConstants.smallRadius,
          border: Border.all(
            color: active
                ? GlassConstants.borderPrimary
                : (_hovered
                    ? (isDark ? const Color(0xFF3A3D6A) : GlassConstants.borderMedium)
                    : (isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak)),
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
                    : (isDark ? const Color(0xFF14162A) : GlassConstants.cardBackground),
                borderRadius: GlassConstants.pillRadius,
              ),
              child: Text(
                s.timeRangeLabel,
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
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
                  color: isDark ? const Color(0xFF1E2140) : GlassConstants.violetFill,
                  borderRadius: GlassConstants.pillRadius,
                  border: Border.all(color: GlassConstants.borderPrimary),
                ),
                child: const Text('ACTIVE NOW', style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1, color: GlassConstants.neonViolet)),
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
                      : (isDark ? const Color(0xFF14162A) : GlassConstants.cardBackground),
                  borderRadius: GlassConstants.pillRadius,
                  border: Border.all(
                    color: enabled
                        ? GlassConstants.borderPrimary
                        : (isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak),
                  ),
                ),
                child: Text(
                  enabled ? 'ON' : 'OFF',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: enabled ? GlassConstants.neonCyan : (isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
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
                  backgroundColor: isDark ? const Color(0xFF28141D) : GlassConstants.redFill,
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
