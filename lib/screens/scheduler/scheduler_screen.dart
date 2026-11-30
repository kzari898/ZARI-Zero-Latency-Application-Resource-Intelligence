// ============================================================
//  screens/scheduler/scheduler_screen.dart
//  Module 11 – Prediction Scheduling Manager  (v3: week board)
//  The whole week as seven 24-hour tracks with every quiet window
//  drawn on it (and the one being composed, as a preview), a
//  composer with the live clock, and the rules as a list.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../widgets/app_icon.dart';
import '../../core/constants/glass_constants.dart';
import '../../models/prediction_schedule.dart';
import '../../services/schedule_service.dart';
import '../../services/sqlite_service.dart';
import '../../widgets/clock_widget.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';
import '../../core/motion/motion.dart';

const _dayShort = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _dayFull  = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String _fmtTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _fmtDuration(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

TextStyle _mono(double size, Color color, [FontWeight w = FontWeight.w500]) =>
    GoogleFonts.dmMono(fontSize: size, fontWeight: w, color: color);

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

  Future<void> _pick({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _startTime : _endTime,
      builder: (ctx, child) => _adaptiveTimePicker(ctx, child),
    );
    if (picked == null) return;
    setState(() {
      if (start) { _startTime = picked; } else { _endTime = picked; }
      _validationError = null;
    });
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
            'Quiet window added: ${_dayFull[_selectedDay]} ${_fmtTime(_startTime)}–${_fmtTime(_endTime)}',
            style: const TextStyle(color: GlassConstants.neonGreen),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedules = ref.watch(scheduleProvider);
    final isBlocked = ref.read(scheduleProvider.notifier).isBlockedNow();
    final draft = PredictionSchedule(id: 'draft', dayOfWeek: _selectedDay, startTime: _startTime, endTime: _endTime);

    final active = schedules.where((s) => s.isEnabled).length;
    return PageScaffold(
      id: 'scheduler',
      header: PageHeader(
        eyebrow: 'Intelligence',
        title: 'Prediction scheduler',
        subtitle: schedules.isEmpty
            ? 'Block prediction and preloading during set hours, like meetings or gaming.'
            : '$active of ${schedules.length} quiet windows on · prediction pauses inside them',
        actions: [_LiveStatus(blocked: isBlocked)],
      ),
      sections: [
        _WeekBoard(
          schedules: schedules,
          draft: draft,
          selectedDay: _selectedDay,
          onDaySelected: (d) => setState(() { _selectedDay = d; _validationError = null; }),
        ),
        SplitRow(
          flex: const [4, 6],
          breakpoint: 980,
          equalHeight: true,
          children: [
            _Composer(
              clockStyle: _clockStyle,
              onClockStyleChanged: (s) {
                setState(() => _clockStyle = s);
                _saveClockStyle(s);
              },
              draft: draft,
              validationError: _validationError,
              onDaySelected: (d) => setState(() { _selectedDay = d; _validationError = null; }),
              onPickStart: () => _pick(start: true),
              onPickEnd: () => _pick(start: false),
              onAdd: _addSchedule,
            ),
            _RuleList(
              schedules: schedules,
              onDelete: (id) => ref.read(scheduleProvider.notifier).deleteSchedule(id),
              onToggle: (s) => ref.read(scheduleProvider.notifier).toggleEnabled(s),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Header status pill ────────────────────────────────────────
class _LiveStatus extends StatelessWidget {
  final bool blocked;
  const _LiveStatus({required this.blocked});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = blocked ? GlassConstants.neonViolet : GlassConstants.neonGreen;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: blocked
            ? (isDark ? const Color(0xFF171717) : GlassConstants.violetFill)
            : (isDark ? const Color(0xFF0E211C) : GlassConstants.greenFill),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: blocked ? GlassConstants.borderPrimary : GlassConstants.borderSuccess),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(blocked ? Icons.pause_circle_rounded : Icons.play_circle_rounded, size: 15, color: c),
        const SizedBox(width: 8),
        Text(blocked ? 'Paused now' : 'Predicting now',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c)),
      ]),
    );
  }
}

// ── Week board ────────────────────────────────────────────────
/// One piece of a window on one day's track, in minutes from midnight.
typedef _Span = ({int day, int from, int to, PredictionSchedule rule});

/// Overnight windows become two spans: start→midnight on their day, midnight→end on the next.
List<_Span> _spans(PredictionSchedule s) {
  if (!s.crossesMidnight) {
    return [(day: s.dayOfWeek, from: s.startMinutes, to: s.endMinutes, rule: s)];
  }
  return [
    (day: s.dayOfWeek, from: s.startMinutes, to: 1440, rule: s),
    if (s.endMinutes > 0) (day: s.dayOfWeek % 7 + 1, from: 0, to: s.endMinutes, rule: s),
  ];
}

class _WeekBoard extends StatelessWidget {
  final List<PredictionSchedule> schedules;
  final PredictionSchedule draft;
  final int selectedDay;
  final ValueChanged<int> onDaySelected;
  const _WeekBoard({required this.schedules, required this.draft, required this.selectedDay, required this.onDaySelected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final spans = [for (final s in schedules) ..._spans(s)];
    final draftSpans = _spans(draft);
    final quietMinutes = schedules.where((s) => s.isEnabled).fold<int>(0, (a, s) => a + s.durationMinutes);

    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
          spacing: 20, runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('Your week', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                quietMinutes == 0
                    ? 'No quiet hours yet. Tap a day to start a window on it.'
                    : '${_fmtDuration(quietMinutes)} of quiet time a week · tap a day to plan on it',
                style: theme.textTheme.bodyMedium,
              ),
            ]),
            const Wrap(spacing: 16, runSpacing: 8, children: [
              _Legend(kind: _Kind.on, label: 'Quiet window'),
              _Legend(kind: _Kind.off, label: 'Switched off'),
              _Legend(kind: _Kind.draft, label: 'New window'),
            ]),
          ],
        ),
        const SizedBox(height: 20),
        // Hour axis, aligned with the tracks.
        Row(children: [
          const SizedBox(width: 56),
          Expanded(
            child: LayoutBuilder(builder: (_, c) => SizedBox(
              height: 16,
              child: Stack(clipBehavior: Clip.none, children: [
                for (final h in const [0, 6, 12, 18, 24])
                  Positioned(
                    left: c.maxWidth * h / 24 - (h == 24 ? 22 : h == 0 ? 0 : 11),
                    child: Text(h.toString().padLeft(2, '0'), style: _mono(10.5, scheme.onSurfaceVariant)),
                  ),
              ]),
            )),
          ),
        ]),
        const SizedBox(height: 8),
        for (var day = 1; day <= 7; day++) ...[
          if (day > 1) const SizedBox(height: 6),
          _DayTrack(
            day: day,
            isToday: day == now.weekday,
            selected: day == selectedDay,
            nowMinute: now.hour * 60 + now.minute,
            spans: spans.where((s) => s.day == day).toList(),
            draft: draftSpans.where((s) => s.day == day).toList(),
            onTap: () => onDaySelected(day),
          ),
        ],
      ]),
    );
  }
}

enum _Kind { on, off, draft }

BoxDecoration _spanDecoration(_Kind k, bool isDark, {bool active = false}) => switch (k) {
      _Kind.on => BoxDecoration(
          color: GlassConstants.neonViolet.withValues(alpha: active ? 0.75 : (isDark ? 0.45 : 0.35)),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: GlassConstants.neonViolet.withValues(alpha: 0.9)),
        ),
      _Kind.off => BoxDecoration(
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.18)),
        ),
      _Kind.draft => BoxDecoration(
          color: GlassConstants.neonCyan.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: GlassConstants.neonCyan, width: 1.5),
        ),
    };

class _Legend extends StatelessWidget {
  final _Kind kind;
  final String label;
  const _Legend({required this.kind, required this.label});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 18, height: 10, decoration: _spanDecoration(kind, isDark)),
      const SizedBox(width: 8),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

class _DayTrack extends StatelessWidget {
  final int day;
  final bool isToday, selected;
  final int nowMinute;
  final List<_Span> spans, draft;
  final VoidCallback onTap;
  const _DayTrack({
    required this.day, required this.isToday, required this.selected, required this.nowMinute,
    required this.spans, required this.draft, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor = selected ? GlassConstants.neonCyan : (isToday ? scheme.onSurface : scheme.onSurfaceVariant);

    return Semantics(
      button: true,
      selected: selected,
      label: '${_dayFull[day]}, ${spans.length} quiet window${spans.length == 1 ? '' : 's'}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Row(children: [
            SizedBox(
              width: 56,
              child: Row(children: [
                Text(_dayShort[day], style: _mono(12, labelColor, isToday || selected ? FontWeight.w500 : FontWeight.w400)),
                if (isToday) ...[
                  const SizedBox(width: 6),
                  Container(width: 5, height: 5, decoration: const BoxDecoration(color: GlassConstants.neonCyan, shape: BoxShape.circle)),
                ],
              ]),
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, c) {
                final w = c.maxWidth;
                double x(int minute) => w * minute / 1440;
                return AnimatedContainer(
                  duration: Motion.of(context, Motion.panel),
                  height: 30,
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withValues(alpha: selected ? 0.07 : 0.035),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: selected
                          ? GlassConstants.neonCyan.withValues(alpha: 0.5)
                          : scheme.onSurface.withValues(alpha: 0.06),
                    ),
                  ),
                  child: Stack(clipBehavior: Clip.none, children: [
                    // Faint 3-hour grid
                    for (var h = 3; h < 24; h += 3)
                      Positioned(
                        left: x(h * 60), top: 6, bottom: 6,
                        child: Container(width: 1, color: scheme.onSurface.withValues(alpha: h % 6 == 0 ? 0.10 : 0.05)),
                      ),
                    for (final s in spans)
                      Positioned(
                        left: x(s.from), width: (x(s.to) - x(s.from)).clamp(3.0, w), top: 4, bottom: 4,
                        child: Tooltip(
                          message: '${_dayFull[s.rule.dayOfWeek]} ${s.rule.timeRangeLabel}${s.rule.isEnabled ? '' : ' (off)'}',
                          child: Container(
                            decoration: _spanDecoration(
                              s.rule.isEnabled ? _Kind.on : _Kind.off, isDark,
                              active: s.rule.isActiveNow(DateTime.now()),
                            ),
                          ),
                        ),
                      ),
                    for (final s in draft)
                      Positioned(
                        left: x(s.from), width: (x(s.to) - x(s.from)).clamp(3.0, w), top: 2, bottom: 2,
                        child: IgnorePointer(child: Container(decoration: _spanDecoration(_Kind.draft, isDark))),
                      ),
                    if (isToday)
                      Positioned(
                        left: x(nowMinute) - 1, top: -3, bottom: -3,
                        child: IgnorePointer(
                          child: Container(
                            width: 2,
                            decoration: BoxDecoration(
                              color: GlassConstants.neonCyan,
                              borderRadius: BorderRadius.circular(1),
                              boxShadow: [BoxShadow(color: GlassConstants.neonCyan.withValues(alpha: 0.6), blurRadius: 6)],
                            ),
                          ),
                        ),
                      ),
                  ]),
                );
              }),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Composer ──────────────────────────────────────────────────
class _Composer extends StatelessWidget {
  final ClockStyle clockStyle;
  final ValueChanged<ClockStyle> onClockStyleChanged;
  final PredictionSchedule draft;
  final String? validationError;
  final ValueChanged<int> onDaySelected;
  final VoidCallback onPickStart, onPickEnd, onAdd;

  const _Composer({
    required this.clockStyle,
    required this.onClockStyleChanged,
    required this.draft,
    required this.validationError,
    required this.onDaySelected,
    required this.onPickStart,
    required this.onPickEnd,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final next = _dayFull[draft.dayOfWeek % 7 + 1];

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Live clock: the time the windows are measured against.
          Center(child: ClockWidget(style: clockStyle)),
          const SizedBox(height: 12),
          ClockStyleSelector(selected: clockStyle, onChanged: onClockStyleChanged),
          const SizedBox(height: 24),
          Divider(height: 1, color: scheme.onSurface.withValues(alpha: 0.08)),
          const SizedBox(height: 24),

          Text('New quiet window', style: theme.textTheme.titleMedium),
          const SizedBox(height: 16),

          // Day: seven equal segments.
          Text('Day', style: theme.textTheme.labelMedium),
          const SizedBox(height: 8),
          Row(children: [
            for (var d = 1; d <= 7; d++) ...[
              if (d > 1) const SizedBox(width: 6),
              Expanded(child: _DayChip(day: d, selected: d == draft.dayOfWeek, onTap: () => onDaySelected(d))),
            ],
          ]),
          const SizedBox(height: 20),

          // From → To
          Row(children: [
            Expanded(child: _TimeTile(label: 'From', time: draft.startTime, onTap: onPickStart)),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 22, 10, 0),
              child: Icon(Icons.arrow_forward_rounded, size: 18, color: scheme.onSurfaceVariant),
            ),
            Expanded(child: _TimeTile(label: 'To', time: draft.endTime, onTap: onPickEnd)),
          ]),
          const SizedBox(height: 12),
          Text(
            draft.startMinutes == draft.endMinutes
                ? 'Start and end are the same time.'
                : draft.crossesMidnight
                    ? '${_fmtDuration(draft.durationMinutes)} · runs past midnight into $next'
                    : '${_fmtDuration(draft.durationMinutes)} on ${_dayFull[draft.dayOfWeek]}',
            style: _mono(12, draft.crossesMidnight ? GlassConstants.neonAmber : scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),

          if (validationError != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF241214) : GlassConstants.redFill,
                borderRadius: GlassConstants.smallRadius,
                border: Border.all(color: GlassConstants.borderDanger),
              ),
              child: Row(children: [
                const Icon(Icons.warning_rounded, size: 16, color: GlassConstants.neonRed),
                const SizedBox(width: 10),
                Expanded(child: Text(validationError!, style: const TextStyle(fontSize: 12.5, color: GlassConstants.neonRed))),
              ]),
            ),
            const SizedBox(height: 16),
          ],

          SizedBox(
            height: 44,
            child: ElevatedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add quiet window'),
            ),
          ),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.shield_outlined, size: 15, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Inside a window ZARI stops predicting and preloading. Safety checks keep running.',
                style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final int day;
  final bool selected;
  final VoidCallback onTap;
  const _DayChip({required this.day, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: _dayFull[day],
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: GlassConstants.smallRadius,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.panel),
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? GlassConstants.neonCyan.withValues(alpha: 0.14) : scheme.onSurface.withValues(alpha: 0.04),
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(
                color: selected ? GlassConstants.neonCyan.withValues(alpha: 0.7) : scheme.onSurface.withValues(alpha: 0.08),
              ),
            ),
            child: Text(
              _dayShort[day].substring(0, 2),
              style: _mono(12, selected ? GlassConstants.neonCyan : scheme.onSurfaceVariant, selected ? FontWeight.w500 : FontWeight.w400),
            ),
          ),
        ),
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  final String label;
  final TimeOfDay time;
  final VoidCallback onTap;
  const _TimeTile({required this.label, required this.time, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: theme.textTheme.labelMedium),
      const SizedBox(height: 8),
      Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: GlassConstants.smallRadius,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.04),
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: scheme.onSurface.withValues(alpha: 0.10)),
            ),
            child: Row(children: [
              Text(_fmtTime(time), style: _mono(22, scheme.onSurface)),
              const Spacer(),
              Icon(Icons.schedule_rounded, size: 16, color: scheme.onSurfaceVariant),
            ]),
          ),
        ),
      ),
    ]);
  }
}

// ── Rule list ─────────────────────────────────────────────────
class _RuleList extends StatelessWidget {
  final List<PredictionSchedule> schedules;
  final Future<void> Function(String) onDelete;
  final Future<void> Function(PredictionSchedule) onToggle;
  const _RuleList({required this.schedules, required this.onDelete, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (schedules.isEmpty) {
      return GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const EmptyMark(Icons.event_available_rounded),
            const SizedBox(height: 20),
            Text('No quiet windows yet', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Pick a day and a time range, then add it.', style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
          ]),
        ),
      );
    }

    final sorted = [...schedules]
      ..sort((a, b) => a.dayOfWeek != b.dayOfWeek ? a.dayOfWeek - b.dayOfWeek : a.startMinutes - b.startMinutes);

    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('Quiet windows', style: theme.textTheme.titleMedium)),
          AnimatedNumber(
            '${schedules.length} rule${schedules.length == 1 ? '' : 's'}',
            duration: Motion.chart,
            style: _mono(12, theme.colorScheme.onSurfaceVariant),
          ),
        ]),
        const SizedBox(height: 16),
        for (var i = 0; i < sorted.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          // A rule slides in once: on the first open, or when it is added.
          Entrance(
            id: 'rule:${sorted[i].id}',
            child: _RuleRow(
              schedule: sorted[i],
              onDelete: () => onDelete(sorted[i].id),
              onToggle: () => onToggle(sorted[i]),
            ),
          ),
        ],
      ]),
    );
  }
}

class _RuleRow extends StatelessWidget {
  final PredictionSchedule schedule;
  final VoidCallback onDelete, onToggle;
  const _RuleRow({required this.schedule, required this.onDelete, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = schedule;
    final on = s.isEnabled;
    final live = s.isActiveNow(DateTime.now());
    final ink = on ? scheme.onSurface : scheme.onSurfaceVariant;

    return AnimatedContainer(
      duration: Motion.of(context, Motion.panel),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: live ? GlassConstants.neonViolet.withValues(alpha: 0.10) : scheme.onSurface.withValues(alpha: 0.03),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(
          color: live ? GlassConstants.neonViolet.withValues(alpha: 0.5) : scheme.onSurface.withValues(alpha: 0.08),
        ),
      ),
      child: Row(children: [
        // Day badge
        Container(
          width: 46, height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: (on ? GlassConstants.neonViolet : scheme.onSurface).withValues(alpha: on ? 0.14 : 0.05),
            borderRadius: GlassConstants.smallRadius,
          ),
          child: Text(_dayShort[s.dayOfWeek], style: _mono(12.5, on ? GlassConstants.neonViolet : scheme.onSurfaceVariant)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(s.timeRangeLabel, style: _mono(16, ink)),
              if (live)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: GlassConstants.neonViolet.withValues(alpha: 0.18),
                    borderRadius: GlassConstants.pillRadius,
                  ),
                  child: Text('Active now', style: _mono(10.5, GlassConstants.neonViolet)),
                ),
            ]),
            const SizedBox(height: 6),
            // The window on a 24-hour bar.
            _MiniBar(schedule: s),
            const SizedBox(height: 6),
            Text(
              s.crossesMidnight
                  ? '${_fmtDuration(s.durationMinutes)} · ends ${_dayFull[s.dayOfWeek % 7 + 1]} morning'
                  : _fmtDuration(s.durationMinutes),
              style: theme.textTheme.bodySmall,
            ),
          ]),
        ),
        const SizedBox(width: 12),
        Tooltip(
          message: on ? 'Switch this window off' : 'Switch this window on',
          child: Switch(value: on, onChanged: (_) => onToggle()),
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline_rounded, size: 18),
          color: scheme.onSurfaceVariant,
          hoverColor: GlassConstants.neonRed.withValues(alpha: 0.12),
          tooltip: 'Delete ${_dayFull[s.dayOfWeek]} ${s.timeRangeLabel}',
          onPressed: onDelete,
        ),
      ]),
    );
  }
}

class _MiniBar extends StatelessWidget {
  final PredictionSchedule schedule;
  const _MiniBar({required this.schedule});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = schedule.isEnabled ? GlassConstants.neonViolet : scheme.onSurfaceVariant;
    final s = schedule.startMinutes, e = schedule.endMinutes;
    // Overnight: the tail on the left (next morning), the head on the right (tonight).
    final cuts = schedule.crossesMidnight
        ? [(0, e, true), (e, s, false), (s, 1440, true)]
        : [(0, s, false), (s, e, true), (e, 1440, false)];
    // Flex row, not LayoutBuilder, so the rule list can sit in an equal-height SplitRow.
    return Container(
      height: 4,
      decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(2)),
      child: Row(children: [
        for (final (a, b, on) in cuts)
          if (b > a)
            Expanded(
              flex: b - a,
              child: on ? Container(decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))) : const SizedBox(),
            ),
      ]),
    );
  }
}
