// ============================================================
//  widgets/status_indicator.dart
//  Animated pulsing dot with label – running / idle / warning.
// ============================================================

import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';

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
  late AnimationController _ctrl;
  late Animation<double>   _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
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
    SystemStatus.running => 'RUNNING',
    SystemStatus.idle    => 'IDLE',
    SystemStatus.warning => 'WARNING',
    SystemStatus.blocked => 'BLOCKED',
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _pulse,
          builder: (_, __) => Opacity(
            opacity: _pulse.value,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: _color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: _color.withValues(alpha: 0.7),
                    blurRadius: 8,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          widget.label ?? _defaultLabel,
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
            color: _color,
          ),
        ),
      ],
    );
  }
}
