// ============================================================
//  widgets/status_indicator.dart
//  Status dot with label – running / idle / warning / blocked.
//  A soft ring grows out of the dot once when the status turns to
//  "running" (motion answers a change). No repeating loop: a ring every
//  few seconds kept the window redrawing (~10% of a core on Safety).
// ============================================================

import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';
import '../core/motion/motion.dart';

enum SystemStatus { running, idle, warning, blocked }

class StatusIndicator extends StatefulWidget {
  final SystemStatus status;
  final String? label;

  const StatusIndicator({
    super.key,
    required this.status,
    this.label,
  });

  @override
  State<StatusIndicator> createState() => _StatusIndicatorState();
}

class _StatusIndicatorState extends State<StatusIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _wasRunning = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(StatusIndicator old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final running = widget.status == SystemStatus.running;
    if (running && !_wasRunning && !Motion.reduced(context)) _ctrl.forward(from: 0);
    if (!running) _ctrl..stop()..value = 0;
    _wasRunning = running;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Color get _color => switch (widget.status) {
    SystemStatus.running => GlassConstants.neonGreen,
    SystemStatus.idle    => GlassConstants.neonCyan,
    SystemStatus.warning => GlassConstants.neonAmber,
    SystemStatus.blocked => GlassConstants.neonRed,
  };

  String get _defaultLabel => switch (widget.status) {
    SystemStatus.running => 'Running',
    SystemStatus.idle    => 'Idle',
    SystemStatus.warning => 'Warning',
    SystemStatus.blocked => 'Blocked',
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(child: SizedBox(
          width: 18, height: 18,
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, __) {
              final t = _ctrl.value;
              return Stack(alignment: Alignment.center, children: [
                if (_ctrl.isAnimating && t < 1)
                  Container(
                    width: 8 + 10 * Motion.enterCurve.transform(t),
                    height: 8 + 10 * Motion.enterCurve.transform(t),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _color.withValues(alpha: 0.6 * (1 - t)), width: 1.5),
                    ),
                  ),
                AnimatedContainer(
                  duration: Motion.of(context, Motion.panel),
                  width: 8, height: 8,
                  decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
                ),
              ]);
            },
          ),
        )),
        const SizedBox(width: 6),
        AnimatedDefaultTextStyle(
          duration: Motion.of(context, Motion.panel),
          // Built on the inherited style: this widget replaces DefaultTextStyle, not merges it.
          style: DefaultTextStyle.of(context).style.copyWith(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            color: _color,
          ),
          child: Text(widget.label ?? _defaultLabel),
        ),
      ],
    );
  }
}
