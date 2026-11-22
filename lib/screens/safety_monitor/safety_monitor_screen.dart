// ============================================================
//  screens/safety_monitor/safety_monitor_screen.dart
//  Module 7 – Safety Monitor
//  v2: configurable temperature threshold with slider UI
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/glass_constants.dart';
import '../../services/safety_settings_service.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/status_indicator.dart';
import '../../core/motion/motion.dart';

class SafetyMonitorScreen extends ConsumerWidget {
  const SafetyMonitorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor  = ref.watch(systemMonitorProvider);
    final safety   = monitor.safetyState;
    final settings = ref.watch(safetySettingsProvider);
    final theme    = Theme.of(context);

    final isDark = theme.brightness == Brightness.dark;
    final isBlocked = safety.isBlocked;
    final accent    = isBlocked ? GlassConstants.neonRed : GlassConstants.neonGreen;

    return Entrance(
      id: 'safety',
      child: Padding(
      padding: const EdgeInsets.all(32),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ───────────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 4),
                    Text(
                      'SAFETY MONITOR',
                      style: theme.textTheme.headlineLarge
                          ?.copyWith(letterSpacing: 5),
                    ),
                    Text('Real-time system health & AI safety guards',
                        style: theme.textTheme.bodyMedium),
                  ],
                ),
                StatusIndicator(
                  status: isBlocked
                      ? SystemStatus.blocked
                      : SystemStatus.running,
                  label: isBlocked ? 'PRE-LOAD BLOCKED' : 'ALL CLEAR',
                ),
              ],
            ),
            const SizedBox(height: 32),

            // ── Safety status card ────────────────────────────
            GlassCard(
              borderColor: isBlocked
                  ? GlassConstants.borderDanger
                  : GlassConstants.borderSuccess,
              backgroundColor: isBlocked
                  ? (isDark ? const Color(0xFF28141D) : GlassConstants.redFill)
                  : (isDark ? const Color(0xFF132A24) : GlassConstants.greenFill),
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isBlocked
                            ? Icons.shield_outlined
                            : Icons.shield_rounded,
                        color: accent,
                        size: 32,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          isBlocked
                              ? 'SAFETY PROTOCOL ACTIVE'
                              : 'SYSTEM WITHIN SAFE PARAMETERS',
                          style: theme.textTheme.headlineMedium
                              ?.copyWith(color: accent, letterSpacing: 2),
                        ),
                      ),
                    ],
                  ),
                  if (isBlocked && safety.message.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      safety.message,
                      style: const TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 13,
                        color: GlassConstants.neonRed,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ── Readings row ──────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: GlassCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.thermostat_rounded,
                                size: 16, color: GlassConstants.neonCyan),
                            const SizedBox(width: 8),
                            Text('TEMPERATURE', style: theme.textTheme.labelSmall),
                          ],
                        ),
                        const SizedBox(height: 8),
                        AnimatedNumber(
                          safety.currentTemp != null
                              ? '${safety.currentTemp!.toStringAsFixed(1)} °C'
                              : 'N/A',
                          duration: Motion.chart,
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            color: (safety.currentTemp ?? 0) >
                                    safety.tempThreshold
                                ? GlassConstants.neonRed
                                : GlassConstants.neonCyan,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Threshold: ${safety.tempThreshold.toStringAsFixed(0)} °C',
                          style: theme.textTheme.bodyMedium,
                        ),
                        // Mini progress bar
                        if (safety.currentTemp != null) ...[
                          const SizedBox(height: 8),
                          _ThresholdBar(
                            value: (safety.currentTemp! / (safety.tempThreshold * 1.5)).clamp(0.0, 1.0),
                            marker: 1 / 1.5,   // the limit sits at 2/3 of the bar
                            color: (safety.currentTemp ?? 0) > safety.tempThreshold
                                ? GlassConstants.neonRed
                                : GlassConstants.neonCyan,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: GlassCard(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.battery_full_rounded,
                                size: 16, color: GlassConstants.neonGreen),
                            const SizedBox(width: 8),
                            Text('BATTERY', style: theme.textTheme.labelSmall),
                          ],
                        ),
                        const SizedBox(height: 8),
                        AnimatedNumber(
                          safety.currentBattery != null
                              ? '${safety.currentBattery!.toStringAsFixed(0)} %'
                              : 'N/A',
                          duration: Motion.chart,
                          style: TextStyle(
                            fontFamily: 'JetBrainsMono',
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            color: (safety.currentBattery ?? 100) <
                                    safety.batteryThreshold
                                ? GlassConstants.neonRed
                                : GlassConstants.neonGreen,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Threshold: ${safety.batteryThreshold.toStringAsFixed(0)} %',
                                style: theme.textTheme.bodyMedium),
                            if (safety.isPluggedIn != null)
                              Row(
                                children: [
                                  Icon(
                                    safety.isPluggedIn!
                                        ? Icons.power_rounded
                                        : Icons.power_off_rounded,
                                    size: 14,
                                    color: safety.isPluggedIn!
                                        ? GlassConstants.neonGreen
                                        : (isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    safety.isPluggedIn!
                                        ? 'Plugged in'
                                        : 'Unplugged',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: safety.isPluggedIn!
                                          ? GlassConstants.neonGreen
                                          : (isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        // Mini battery bar
                        if (safety.currentBattery != null) ...[
                          const SizedBox(height: 8),
                          _ThresholdBar(
                            value: (safety.currentBattery! / 100).clamp(0.0, 1.0),
                            marker: (safety.batteryThreshold / 100).clamp(0.0, 1.0),
                            color: (safety.currentBattery ?? 100) < safety.batteryThreshold
                                ? GlassConstants.neonRed
                                : GlassConstants.neonGreen,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // ── Threshold Settings ────────────────────────────
            settings.when(
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
              data: (cfg) => _ThresholdSettingsCard(
                settings: cfg,
                onTempChanged: (v) => ref
                    .read(safetySettingsProvider.notifier)
                    .setTempThreshold(v),
                onReset: () =>
                    ref.read(safetySettingsProvider.notifier).resetToDefaults(),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

// ── Threshold settings card ───────────────────────────────────
class _ThresholdSettingsCard extends StatefulWidget {
  final SafetySettings settings;
  final ValueChanged<double> onTempChanged;
  final VoidCallback onReset;

  const _ThresholdSettingsCard({
    required this.settings,
    required this.onTempChanged,
    required this.onReset,
  });

  @override
  State<_ThresholdSettingsCard> createState() =>
      _ThresholdSettingsCardState();
}

class _ThresholdSettingsCardState extends State<_ThresholdSettingsCard> {
  late double _tempValue;

  @override
  void initState() {
    super.initState();
    _tempValue = widget.settings.tempThresholdC;
  }

  @override
  void didUpdateWidget(_ThresholdSettingsCard old) {
    super.didUpdateWidget(old);
    if (old.settings.tempThresholdC != widget.settings.tempThresholdC) {
      _tempValue = widget.settings.tempThresholdC;
    }
  }

  Color get _sliderColor {
    if (_tempValue <= 50) return GlassConstants.neonGreen;
    if (_tempValue <= 60) return GlassConstants.neonAmber;
    return GlassConstants.neonRed;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark ? GlassConstants.neonCyan.withValues(alpha: 0.15) : GlassConstants.cyanFill,
                  borderRadius: GlassConstants.smallRadius,
                ),
                child: const Icon(Icons.tune_rounded,
                    size: 16, color: GlassConstants.neonCyan),
              ),
              const SizedBox(width: 12),
              Text('SAFETY THRESHOLDS',
                  style: theme.textTheme.labelSmall),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  setState(() => _tempValue = SafetySettings.defaultTempC);
                  widget.onReset();
                },
                icon: const Icon(Icons.restart_alt_rounded, size: 14),
                label: const Text('RESET TO DEFAULT',
                    style: TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 10)),
                style: TextButton.styleFrom(
                    foregroundColor: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted),
              ),
            ],
          ),
          const Divider(height: 24),

          // Temperature slider
          Row(
            children: [
              const Icon(Icons.thermostat_rounded,
                  size: 18, color: GlassConstants.neonCyan),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('CPU TEMPERATURE THRESHOLD',
                            style: theme.textTheme.bodyMedium),
                        Container(
                          padding: const EdgeInsets.symmetric(
                               horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: _sliderColor.withValues(alpha: 0.12),
                            borderRadius: GlassConstants.pillRadius,
                            border: Border.all(
                                color: _sliderColor.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            '${_tempValue.round()} °C',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _sliderColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: _sliderColor,
                        thumbColor: _sliderColor,
                        overlayColor: _sliderColor.withValues(alpha: 0.15),
                        inactiveTrackColor: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
                        trackHeight: 4,
                      ),
                      child: Slider(
                        value: _tempValue,
                        min: 30,
                        max: 80,
                        divisions: 50,
                        onChanged: (v) => setState(() => _tempValue = v),
                        onChangeEnd: widget.onTempChanged,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('30°C',
                            style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 9,
                                color: GlassConstants.neonGreen)),
                        Text('SAFE: ≤ 45°C  |  WARN: 45–60°C  |  HOT: > 60°C',
                            style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 9,
                                color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted)),
                        Text('80°C',
                            style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 9,
                                color: GlassConstants.neonRed)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF12151A) : GlassConstants.violetFill,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: isDark ? const Color(0xFF262B33) : GlassConstants.borderPrimary),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded,
                    size: 14, color: GlassConstants.neonViolet),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'When CPU temperature exceeds the threshold, AI pre-loading is paused to protect your hardware. Default is 40°C.',
                    style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10,
                        color: GlassConstants.neonViolet),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// A thin level bar that glides to its value, its colour easing across the
/// limit, with a tick where the safety limit is.
class _ThresholdBar extends StatelessWidget {
  final double value, marker;
  final Color color;
  const _ThresholdBar({required this.value, required this.marker, required this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 12,
      child: Stack(alignment: Alignment.center, children: [
        ClipRRect(
          borderRadius: GlassConstants.pillRadius,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value),
            duration: Motion.of(context, Motion.chart),
            curve: Motion.ease,
            builder: (_, v, __) => TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: color),
              duration: Motion.of(context, Motion.chart),
              builder: (_, c, __) => LinearProgressIndicator(
                value: v,
                minHeight: 4,
                backgroundColor: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
                valueColor: AlwaysStoppedAnimation<Color>(c ?? color),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment(-1 + 2 * marker, 0),
          child: Container(
            width: 2, height: 12,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFFE6E8EB) : const Color(0xFF1B1F24),
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ),
      ]),
    );
  }
}
