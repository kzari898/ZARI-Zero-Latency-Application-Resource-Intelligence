// ============================================================
//  screens/inference/feature_inference_screen.dart
//  Module 9 – Feature Inference
//  Runs TFLite inference, shows confidence %, top-K predictions,
//  and activates Neon Green "PRE-LOAD" state when confidence>85%.
// ============================================================


import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:percent_indicator/percent_indicator.dart';

import '../../core/guards/connectivity_guard.dart';
import '../../core/constants/glass_constants.dart';
import '../../models/context_vector.dart';
import '../../services/system_monitor.dart';
import '../../services/tflite_inference.dart';
import '../../services/sqlite_service.dart';
import '../../services/firebase_service.dart';
import '../../services/app_prefs_service.dart';
import '../../widgets/glass_card.dart';

/// ── Prediction state provider ─────────────────────────────────
final predictionProvider =
    NotifierProvider<PredictionNotifier, PredictionState>(
      PredictionNotifier.new,
    );

class PredictionState {
  final bool isRunning;
  final InferencePrediction? prediction;
  final String? error;
  final String? savedId;   // SQLite row id for feedback

  const PredictionState({
    this.isRunning = false,
    this.prediction,
    this.error,
    this.savedId,
  });
}

class PredictionNotifier extends Notifier<PredictionState> {
  late TFLiteInferenceService _service;

  @override
  PredictionState build() {
    _service = ref.read(tfliteServiceProvider);
    return const PredictionState();
  }

  Future<void> runInference(RawContextSnapshot snapshot) async {
    state = const PredictionState(isRunning: true);
    await Future.delayed(const Duration(milliseconds: 600));
    try {
      if (!_service.isLoaded) {
        await _service.loadModel();
      }
      InferencePrediction? result = _service.predict(snapshot);
      result ??= _mockPrediction(snapshot);

      // ── Apply blacklist / pinned rules ────────────────────────
      final prefs = ref.read(appPrefsProvider).value;
      final blacklist = prefs?.blacklistedApps ?? [];
      final pinned    = prefs?.pinnedApps ?? [];

      // If top-1 is blacklisted, slide to first non-blacklisted
      if (blacklist.contains(result.predictedAppName)) {
        final fallback = result.topK.firstWhere(
          (p) => !blacklist.contains(p.appName),
          orElse: () => result!.topK.first,
        );
        result = InferencePrediction(
          predictedAppName: fallback.appName,
          confidenceScore:  fallback.probability,
          shouldPreload:    pinned.contains(fallback.appName) || fallback.probability >= 0.85,
          topK: result.topK,
          predictedAt: DateTime.now(),
        );
      }

      // If top-1 is pinned, force preload
      if (pinned.contains(result.predictedAppName)) {
        result = InferencePrediction(
          predictedAppName: result.predictedAppName,
          confidenceScore:  result.confidenceScore,
          shouldPreload:    true,
          topK: result.topK,
          predictedAt: result.predictedAt,
        );
      }

      // ── Persist to SQLite ───────────────────────────────
      final firebaseService = ref.read(firebaseServiceProvider);
      final uid = firebaseService.currentUser?.uid ?? 'local';
      final rowId = const String.fromEnvironment('') != ''
          ? '' : DateTime.now().millisecondsSinceEpoch.toString();
      await DatabaseHelper.instance.insertInferenceRecord(
        userId: uid,
        predictedApp: result.predictedAppName,
        confidence: result.confidenceScore,
      );
      // Invalidate history provider so dashboard chart updates
      ref.invalidate(inferenceHistoryProvider);

      state = PredictionState(prediction: result, savedId: rowId);
    } catch (e) {
      debugPrint('[PredictionNotifier] error, using mock: $e');
      final mock = _mockPrediction(snapshot);
      state = PredictionState(prediction: mock);
    }
  }

  Future<void> markCorrect(bool correct) async {
    final sid = state.savedId;
    if (sid == null) return;
    await DatabaseHelper.instance.markInferenceCorrect(sid, correct);
    ref.invalidate(inferenceHistoryProvider);
  }

  /// Deterministic mock based on hour-of-day context
  InferencePrediction _mockPrediction(RawContextSnapshot snap) {
    final hour = snap.capturedAt.hour;
    final labels = [
      if (hour < 9)  ('Chrome',    0.91),
      if (hour < 9)  ('Slack',     0.62),
      if (hour < 9)  ('Outlook',   0.54),
      if (hour >= 9 && hour < 17) ('VSCode',    0.88),
      if (hour >= 9 && hour < 17) ('Chrome',    0.71),
      if (hour >= 9 && hour < 17) ('Slack',     0.60),
      if (hour >= 17) ('Spotify',   0.85),
      if (hour >= 17) ('Steam',     0.69),
      if (hour >= 17) ('Discord',   0.55),
      ('Firefox',    0.41),
      ('Zoom',       0.38),
    ];
    final topK = labels.take(5).map((e) =>
        AppProbability(appName: e.$1, probability: e.$2)).toList();
    return InferencePrediction(
      predictedAppName: topK.first.appName,
      confidenceScore:  topK.first.probability,
      shouldPreload:    topK.first.probability >= 0.85,
      topK: topK,
      predictedAt: DateTime.now(),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  Screen
// ══════════════════════════════════════════════════════════════
class FeatureInferenceScreen extends ConsumerStatefulWidget {
  const FeatureInferenceScreen({super.key});

  @override
  ConsumerState<FeatureInferenceScreen> createState() =>
      _FeatureInferenceScreenState();
}

class _FeatureInferenceScreenState
    extends ConsumerState<FeatureInferenceScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  // Build a mock snapshot from live system data
  RawContextSnapshot _buildSnapshot() {
    final monitor = ref.read(systemMonitorProvider);
    final ram     = monitor.ramMetrics;

    return RawContextSnapshot(
      capturedAt: DateTime.now(),
      wifiConnected: true,
      wifiSsid: 'HomeNet',
      wifiSignalDbm: -62,
      bluetoothEnabled: true,
      bluetoothConnectedDevices: 2,
      batteryPercent: monitor.safetyState.currentBattery ?? 85.0,
      isCharging: false,
      temperatureCelsius: monitor.safetyState.currentTemp ?? 32.0,
      ramUsagePercent: ram?.usagePercent ?? 55.0,
      activeAppCount: monitor.processes.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final predState = ref.watch(predictionProvider);
    final theme     = Theme.of(context);

    final shouldPreload = predState.prediction?.shouldPreload ?? false;
    final liveSnap = _buildSnapshot();

    return ConnectivityGuard(
      child: FadeTransition(
        opacity: CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          decoration: BoxDecoration(
            gradient: shouldPreload
                ? LinearGradient(
              colors: [
                GlassConstants.neonGreen.withValues(alpha: 0.04),
                Colors.transparent,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            )
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InferenceHeader(
                  theme: theme,
                  shouldPreload: shouldPreload,
                  onRun: predState.isRunning
                      ? null
                      : () => ref
                      .read(predictionProvider.notifier)
                      .runInference(liveSnap),
                ),
                const SizedBox(height: 32),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          children: [
                            _ContextSnapshotCard(snapshot: liveSnap),
                            const SizedBox(height: 16),
                            _FeatureVectorCard(snapshot: liveSnap),
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 3,
                        child: predState.isRunning
                            ? const _LoadingCard()
                            : predState.error != null
                            ? _ErrorCard(message: predState.error!)
                            : predState.prediction != null
                            ? _PredictionResultCard(
                                prediction: predState.prediction!,
                              )
                            : const _IdlePromptCard(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────
class _InferenceHeader extends StatelessWidget {
  final ThemeData theme;
  final bool shouldPreload;
  final VoidCallback? onRun;

  const _InferenceHeader({
    required this.theme,
    required this.shouldPreload,
    required this.onRun,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Removed Module Label
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  'FEATURE INFERENCE',
                  style: theme.textTheme.headlineLarge
                      ?.copyWith(letterSpacing: 5),
                ),
                if (shouldPreload) ...[
                  const SizedBox(width: 20),
                  _PreloadGlowBadge(),
                ],
              ],
            ),
          ],
        ),
        ElevatedButton.icon(
          onPressed: onRun,
          icon: const Icon(Icons.psychology_rounded, size: 18),
          label: const Text('RUN INFERENCE'),
        ),
      ],
    );
  }
}

// ── Pre-load badge (neon green, animated) ─────────────────────
class _PreloadGlowBadge extends StatefulWidget {
  @override
  State<_PreloadGlowBadge> createState() => _PreloadGlowBadgeState();
}

class _PreloadGlowBadgeState extends State<_PreloadGlowBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              GlassConstants.neonGreen
                  .withValues(alpha: 0.15 + _ctrl.value * 0.15),
              GlassConstants.neonCyan
                  .withValues(alpha: 0.1 + _ctrl.value * 0.1),
            ],
          ),
          borderRadius: GlassConstants.pillRadius,
          border: Border.all(
            color: GlassConstants.neonGreen
                .withValues(alpha: 0.4 + _ctrl.value * 0.4),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: GlassConstants.neonGreen
                  .withValues(alpha: 0.2 + _ctrl.value * 0.25),
              blurRadius: 16 + _ctrl.value * 8,
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bolt_rounded, size: 14,
                color: GlassConstants.neonGreen),
            SizedBox(width: 6),
            Text(
              'PRE-LOAD ACTIVE',
              style: TextStyle(
                fontFamily: 'JetBrainsMono',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                color: GlassConstants.neonGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Context snapshot card ─────────────────────────────────────
class _ContextSnapshotCard extends StatelessWidget {
  final RawContextSnapshot snapshot;
  const _ContextSnapshotCard({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = [
      ('HOUR', '${snapshot.capturedAt.hour}:00'),
      ('DAY', _dayName(snapshot.capturedAt.weekday)),
      ('WIFI', snapshot.wifiConnected ? 'CONNECTED' : 'OFFLINE'),
      ('SIGNAL', '${snapshot.wifiSignalDbm ?? "N/A"} dBm'),
      ('BT DEVICES', snapshot.bluetoothConnectedDevices.toString()),
      ('BATTERY', '${snapshot.batteryPercent.toStringAsFixed(0)}%'),
      ('TEMP', '${(snapshot.temperatureCelsius ?? 0).toStringAsFixed(1)}°C'),
      ('RAM USAGE', '${snapshot.ramUsagePercent.toStringAsFixed(1)}%'),
    ];

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CONTEXT SNAPSHOT', style: theme.textTheme.labelSmall),
          const SizedBox(height: 14),
          ...items.map(
                (item) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(item.$1, style: theme.textTheme.bodyMedium),
                  Text(
                    item.$2,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 12,
                      color: GlassConstants.neonCyan,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _dayName(int wd) => const [
    '', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'
  ][wd];
}

// ── Feature vector card (live values) ────────────────────────
class _FeatureVectorCard extends StatelessWidget {
  final RawContextSnapshot snapshot;
  const _FeatureVectorCard({required this.snapshot});

  static const _labels = [
    'Hour Norm', 'Day Norm', 'Is Weekend', 'WiFi',
    'Signal', 'BT Enabled', 'BT Devices', 'Battery',
    'Charging', 'Temp', 'RAM Usage', 'App Count',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final vec = FeatureEngineeringEngine().engineer(snapshot);
    final values = vec.features;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('FEATURE VECTOR [12] – LIVE', style: theme.textTheme.labelSmall),
          const SizedBox(height: 14),
          ...List.generate(_labels.length, (i) {
            final v = values[i];
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 90,
                    child: Text(_labels[i],
                      style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted),
                    ),
                  ),
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: v.clamp(0.0, 1.0)),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeOutCubic,
                      builder: (_, anim, __) => ClipRRect(
                        borderRadius: GlassConstants.pillRadius,
                        child: LinearProgressIndicator(
                          value: anim,
                          minHeight: 4,
                          backgroundColor: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
                          valueColor: const AlwaysStoppedAnimation<Color>(GlassConstants.neonViolet),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(v.toStringAsFixed(2),
                    style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: GlassConstants.neonViolet)),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ── Prediction result card ────────────────────────────────────
class _PredictionResultCard extends StatefulWidget {
  final InferencePrediction prediction;
  const _PredictionResultCard({required this.prediction});

  @override
  State<_PredictionResultCard> createState() => _PredictionResultCardState();
}

class _PredictionResultCardState extends State<_PredictionResultCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double>   _scale;
  late final Animation<double>   _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();
    _scale = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme       = Theme.of(context);
    final isDark      = theme.brightness == Brightness.dark;
    final p           = widget.prediction;
    final preload     = p.shouldPreload;
    final accent      = preload ? GlassConstants.neonGreen
        : GlassConstants.neonCyan;
    final bgColor     = preload
        ? (isDark ? const Color(0xFF132A24) : GlassConstants.greenFill)
        : (isDark ? const Color(0xFF14162A) : GlassConstants.cyanFill);
    final borderColor = preload ? GlassConstants.borderSuccess
        : GlassConstants.borderPrimary;

    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: Column(
          children: [
            // ── Main prediction card ───────────────────────
            GlassCard(
              backgroundColor: bgColor,
              borderColor: borderColor,
              shadows: preload ? GlassConstants.dangerShadow : null,
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('PREDICTION RESULT',
                          style: theme.textTheme.labelSmall),
                      if (preload)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF132A24) : GlassConstants.greenFill,
                            borderRadius: GlassConstants.pillRadius,
                            border: Border.all(
                                color: GlassConstants.borderSuccess),
                          ),
                          child: const Text(
                            'PRE-LOADING',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                              color: GlassConstants.neonGreen,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // App name
                  Text(
                    p.predictedAppName.toUpperCase(),
                    style: theme.textTheme.displayMedium?.copyWith(
                      fontSize: 48,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 4,
                      color: accent,
                      shadows: preload
                          ? [
                              Shadow(
                                color: GlassConstants.neonGreen.withValues(alpha: 0.5),
                                blurRadius: 20,
                              ),
                            ]
                          : null,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Circular confidence
                  Center(
                    child: CircularPercentIndicator(
                      radius: 80,
                      lineWidth: 10,
                      percent: p.confidenceScore.clamp(0.0, 1.0),
                      center: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            p.confidenceLabel,
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                          Text(
                            'CONFIDENCE',
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                      progressColor: accent,
                      backgroundColor: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
                      circularStrokeCap: CircularStrokeCap.round,
                      animation: true,
                      animationDuration: 800,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Threshold line
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: GlassConstants.pillRadius,
                          child: Stack(
                            children: [
                              LinearProgressIndicator(
                                value: p.confidenceScore,
                                minHeight: 8,
                                backgroundColor: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
                                valueColor: AlwaysStoppedAnimation<Color>(accent),
                              ),
                              // 85% threshold marker
                              Positioned(
                                left: null,
                                right: null,
                                child: FractionallySizedBox(
                                  widthFactor: 0.85,
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: Container(
                                      width: 2,
                                      height: 8,
                                      color: GlassConstants.neonAmber,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '85% PRE-LOAD THRESHOLD',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 9,
                        letterSpacing: 1,
                        color: GlassConstants.neonAmber,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Was this correct? ──────────────────────────
            _FeedbackRow(),

            const SizedBox(height: 16),

            // ── Top-K ranking ─────────────────────────────
            GlassCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('TOP 5 PREDICTIONS', style: theme.textTheme.labelSmall),
                  const SizedBox(height: 14),
                  ...p.topK.asMap().entries.map((e) {
                    final idx  = e.key;
                    final item = e.value;
                    final barColor = idx == 0 ? accent : GlassConstants.neonViolet;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 24,
                            child: Text(
                              '#${idx + 1}',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 11,
                                color: idx == 0 ? accent : const Color(0xFF6B6F9A),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 120,
                            child: Text(
                              item.appName,
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 12,
                                color: idx == 0 ? accent : (isDark ? const Color(0xFFE8EAFF) : GlassConstants.textPrimary),
                              ),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: GlassConstants.pillRadius,
                              child: LinearProgressIndicator(
                                value: item.probability,
                                minHeight: 4,
                                backgroundColor: isDark ? const Color(0xFF2A2D4A) : GlassConstants.borderWeak,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  barColor.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${(item.probability * 100).toStringAsFixed(1)}%',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              fontSize: 11,
                              color: barColor,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Feedback row (was this correct?) ─────────────────────────
class _FeedbackRow extends ConsumerStatefulWidget {
  const _FeedbackRow();
  @override
  ConsumerState<_FeedbackRow> createState() => _FeedbackRowState();
}

class _FeedbackRowState extends ConsumerState<_FeedbackRow> {
  bool? _rated;

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    if (_rated != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: (_rated! ? GlassConstants.neonGreen : GlassConstants.neonRed).withValues(alpha: 0.08),
          borderRadius: GlassConstants.pillRadius,
          border: Border.all(color: (_rated! ? GlassConstants.neonGreen : GlassConstants.neonRed).withValues(alpha: 0.3)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(_rated! ? Icons.thumb_up_rounded : Icons.thumb_down_rounded,
            size: 14,
            color: _rated! ? GlassConstants.neonGreen : GlassConstants.neonRed),
          const SizedBox(width: 8),
          Text(_rated! ? 'Marked as correct – thanks!' : 'Marked as wrong – model will improve',
            style: TextStyle(
              fontFamily: 'JetBrainsMono', fontSize: 10,
              color: _rated! ? GlassConstants.neonGreen : GlassConstants.neonRed)),
        ]),
      );
    }

    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text('Was this prediction correct?',
        style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted)),
      const SizedBox(width: 12),
      _FeedbackBtn(
        icon: Icons.thumb_up_rounded,
        color: GlassConstants.neonGreen,
        label: 'Yes',
        onTap: () {
          ref.read(predictionProvider.notifier).markCorrect(true);
          setState(() => _rated = true);
        },
      ),
      const SizedBox(width: 8),
      _FeedbackBtn(
        icon: Icons.thumb_down_rounded,
        color: GlassConstants.neonRed,
        label: 'No',
        onTap: () {
          ref.read(predictionProvider.notifier).markCorrect(false);
          setState(() => _rated = false);
        },
      ),
    ]);
  }
}

class _FeedbackBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  const _FeedbackBtn({required this.icon, required this.color, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 11, color: color, fontWeight: FontWeight.w700)),
      ]),
    ),
  );
}

// ── Loading card ──────────────────────────────────────────────
class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(
            color: GlassConstants.neonCyan,
            strokeWidth: 2,
          ),
          const SizedBox(height: 24),
          Text(
            'RUNNING INFERENCE...',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Feature engineering → TFLite → Softmax',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

// ── Idle prompt ───────────────────────────────────────────────
class _IdlePromptCard extends StatelessWidget {
  const _IdlePromptCard();

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.psychology_outlined,
            size: 64,
            color: GlassConstants.neonViolet,
          ),
          const SizedBox(height: 24),
          Text(
            'READY FOR INFERENCE',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: GlassConstants.neonViolet,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Press RUN INFERENCE to analyse the\ncurrent context and predict the next app.',
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ── Error card ────────────────────────────────────────────────
class _ErrorCard extends StatelessWidget {
  final String message;
  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GlassCard(
      borderColor: GlassConstants.borderDanger,
      backgroundColor: isDark ? const Color(0xFF28141D) : GlassConstants.redFill,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline_rounded,
              size: 48, color: GlassConstants.neonRed),
          const SizedBox(height: 16),
          Text(
            'INFERENCE ERROR',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: GlassConstants.neonRed,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}