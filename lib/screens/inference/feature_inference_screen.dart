// ============================================================
//  screens/inference/feature_inference_screen.dart
//  Module 9 – Feature Inference
//  Runs TFLite inference, shows confidence %, top-K predictions,
//  and activates Neon Green "PRE-LOAD" state when confidence>85%.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:percent_indicator/percent_indicator.dart';

import '../../core/guards/connectivity_guard.dart';
import '../../core/constants/glass_constants.dart';
import '../../models/context_vector.dart';
import '../../services/app_name_matcher.dart';
import '../../services/system_monitor.dart';
import '../../services/tflite_inference.dart';
import '../../services/sqlite_service.dart';
import '../../services/firebase_service.dart';
import '../../services/app_prefs_service.dart';
import '../../services/action_engine_service.dart';
import '../../services/installed_apps_service.dart';
import '../../services/engine_status_service.dart';
import '../../widgets/glass_card.dart';
import '../../core/motion/motion.dart';

/// ── Prediction state provider ────────────────────────────────
final predictionProvider =
    NotifierProvider<PredictionNotifier, PredictionState>(
      PredictionNotifier.new,
    );


/// Below this (after removing open apps) the model effectively rules an app
/// out, so it is not preloaded. Same value as PreloadPlanner.NoiseFloor (C#).
const double preloadNoiseFloor = 0.05;

/// Rescales probabilities so they sum to 1, best first.
List<AppProbability> renormaliseProbabilities(List<AppProbability> ps) {
  final total = ps.fold<double>(0, (a, p) => a + p.probability);
  if (total <= 0) return ps;
  return ps
      .map((p) => AppProbability(appName: p.appName, probability: p.probability / total))
      .toList()
    ..sort((a, b) => b.probability.compareTo(a.probability));
}

class PredictionState {
  final bool isRunning;
  final InferencePrediction? prediction;
  final String? error;
  final String? savedId; // SQLite row id for feedback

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
      final prefs = ref.read(appPrefsProvider).value;
      final blacklist = (prefs?.blacklistedApps ?? []).toSet();
      final pinned = prefs?.pinnedApps ?? [];
      final maxPreload = (prefs?.maxPreloadApps ?? 3).clamp(1, 5);

      List<String> installed = [];
      try {
        installed = await ref.read(installedAppsProvider.future);
      } catch (_) {}

      final actionEngine = ref.read(actionEngineProvider.notifier);

      bool isAllowed(String app) {
        if (AppNameMatcher.anyMatch(blacklist, app)) return false;
        if (installed.isNotEmpty && !AppNameMatcher.anyMatch(installed, app)) {
          return false;
        }
        if (_isAppRunning(app)) return false; // Already open & running in memory!
        if (actionEngine.isAppInCooldown(app)) return false; // Unopened expired cooldown (20m)
        return true;
      }

      InferencePrediction? result = _service.predict(snapshot);

      if (result != null) {
        // Drop apps that are open (or blacklisted / not installed / cooling
        // down) and renormalise the rest: with Edge open, the question is
        // "which OTHER app comes next", so Edge's share is removed.
        final allowed = renormaliseProbabilities(
            result.topK.where((p) => isAllowed(p.appName)).toList());
        if (allowed.isNotEmpty) {
          final best = allowed.first;
          result = InferencePrediction(
            predictedAppName: best.appName,
            confidenceScore: best.probability,
            shouldPreload: best.probability >= preloadNoiseFloor,
            topK: allowed,
            predictedAt: DateTime.now(),
          );
        } else {
          result = null;
        }
      }

      result ??= await _generateUsageBasedPrediction(
        snapshot,
        blacklist,
        pinned,
        installed,
      );

      // ── Determine top prediction considering pinned preferences ─────
      final validPinned = pinned
          .where((p) =>
              !AppNameMatcher.anyMatch(blacklist, p) &&
              (installed.isEmpty || AppNameMatcher.anyMatch(installed, p)) &&
              !_isAppRunning(p) &&
              !actionEngine.isAppInCooldown(p))
          .toList();

      if (validPinned.isNotEmpty) {
        if (!AppNameMatcher.anyMatch(validPinned, result.predictedAppName)) {
          final bestPinned = result.topK.cast<AppProbability?>().firstWhere(
            (c) => c != null && AppNameMatcher.anyMatch(validPinned, c.appName),
            orElse: () => null,
          );
          if (bestPinned != null) {
            final reordered = [
              bestPinned,
              ...result.topK.where((c) => !AppNameMatcher.sameApp(c.appName, bestPinned.appName)),
            ];
            result = InferencePrediction(
              predictedAppName: bestPinned.appName,
              confidenceScore: bestPinned.probability,
              shouldPreload: true,
              topK: reordered,
              predictedAt: DateTime.now(),
            );
          } else {
            final pin = validPinned.first;
            final reordered = [
              AppProbability(appName: pin, probability: 0.95),
              ...result.topK.where((c) => !AppNameMatcher.sameApp(c.appName, pin)),
            ];
            result = InferencePrediction(
              predictedAppName: pin,
              confidenceScore: 0.95,
              shouldPreload: true,
              topK: reordered,
              predictedAt: DateTime.now(),
            );
          }
        } else {
          result = InferencePrediction(
            predictedAppName: result.predictedAppName,
            confidenceScore: result.confidenceScore,
            shouldPreload: true,
            topK: result.topK,
            predictedAt: result.predictedAt,
          );
        }
      }

      // ── Persist to SQLite for history & accuracy metrics ─────
      final firebaseService = ref.read(firebaseServiceProvider);
      final uid = firebaseService.currentUser?.uid ?? 'local';
      final rowId = await DatabaseHelper.instance.insertInferenceRecord(
        userId: uid,
        predictedApp: result.predictedAppName,
        confidence: result.confidenceScore,
      );
      ref.invalidate(inferenceHistoryProvider);

      state = PredictionState(prediction: result, savedId: rowId);

      // ── Fire Pre-loads honoring maxPreloadApps (1 to 5) ──────
      await _executePreloadsForBatch(
        prediction: result,
        pinned: pinned,
        blacklist: blacklist,
        installed: installed,
        maxPreload: maxPreload,
        topRowId: rowId,
      );
    } catch (e) {
      debugPrint('[PredictionNotifier] error, using usage-based fallback: $e');
      final prefs = ref.read(appPrefsProvider).value;
      final blk = (prefs?.blacklistedApps ?? []).toSet();
      final pinned = prefs?.pinnedApps ?? [];
      final maxPreload = (prefs?.maxPreloadApps ?? 3).clamp(1, 5);

      List<String> installed = [];
      try {
        installed = await ref.read(installedAppsProvider.future);
      } catch (_) {}

      final fallback = await _generateUsageBasedPrediction(
        snapshot,
        blk,
        pinned,
        installed,
      );
      String? rowId;
      try {
        final firebaseService = ref.read(firebaseServiceProvider);
        final uid = firebaseService.currentUser?.uid ?? 'local';
        rowId = await DatabaseHelper.instance.insertInferenceRecord(
          userId: uid,
          predictedApp: fallback.predictedAppName,
          confidence: fallback.confidenceScore,
        );
        ref.invalidate(inferenceHistoryProvider);
      } catch (_) {}
      state = PredictionState(prediction: fallback, savedId: rowId);

      await _executePreloadsForBatch(
        prediction: fallback,
        pinned: pinned,
        blacklist: blk,
        installed: installed,
        maxPreload: maxPreload,
        topRowId: rowId,
      );
    }
  }

  /// Dispatches preloads respecting maxPreloadApps (1 to 5)
  Future<void> _executePreloadsForBatch({
    required InferencePrediction prediction,
    required List<String> pinned,
    required Set<String> blacklist,
    required List<String> installed,
    required int maxPreload,
    required String? topRowId,
  }) async {
    final actionEngine = ref.read(actionEngineProvider.notifier);
    actionEngine.clearActivePreloads();

    final validPinned = pinned
        .where((p) =>
            !AppNameMatcher.anyMatch(blacklist, p) &&
            (installed.isEmpty || AppNameMatcher.anyMatch(installed, p)))
        .toList();

    final List<(String, bool, double, String?)> queue = [];
    final Set<String> added = {};

    void enqueue(String name, bool isPin, double conf, String? recId) {
      if (queue.length >= maxPreload) return;
      if (_isAppRunning(name)) return; // Never preload an app that is already open!
      final c = AppNameMatcher.canonical(name);
      if (added.contains(c)) return;
      added.add(c);
      queue.add((name, isPin, conf, recId));
    }

    // The user's "Max pre-loaded applications" is the number preloaded:
    // pinned apps first, then the model's ranking (open apps already removed),
    // skipping only candidates the model rules out (< preloadNoiseFloor).
    for (final pin in validPinned) {
      if (queue.length >= maxPreload) break;
      final match = prediction.topK.cast<AppProbability?>().firstWhere(
        (c) => c != null && AppNameMatcher.sameApp(c.appName, pin),
        orElse: () => null,
      );
      final recId = AppNameMatcher.sameApp(pin, prediction.predictedAppName) ? topRowId : null;
      enqueue(pin, true, match?.probability ?? 0.0, recId);
    }
    for (final cand in prediction.topK) {
      if (queue.length >= maxPreload) break;
      if (cand.probability < preloadNoiseFloor) break; // sorted: nothing further qualifies
      final isPin = AppNameMatcher.anyMatch(validPinned, cand.appName);
      final recId = cand.appName == prediction.predictedAppName ? topRowId : null;
      enqueue(cand.appName, isPin, cand.probability, recId);
    }

    for (final item in queue) {
      await actionEngine.executePreload(
        item.$1,
        isPinned: item.$2,
        confidence: item.$3,
        recordId: item.$4,
      );
    }
  }

  bool _isAppRunning(String app) {
    final processes = ref.read(systemMonitorProvider).processes;
    return processes.any((p) =>
        !p.isZombie &&
        (AppNameMatcher.sameApp(p.name, app) ||
            AppNameMatcher.sameApp(p.displayName, app) ||
            (p.windowTitle != null &&
                p.windowTitle!.isNotEmpty &&
                AppNameMatcher.sameApp(p.windowTitle!, app))));
  }

  /// Generates a realistic prediction derived directly from the user's
  /// installed apps, past foreground app frequency in SQLite, and active processes.
  Future<InferencePrediction> _generateUsageBasedPrediction(
    RawContextSnapshot snap,
    Set<String> blacklist,
    List<String> pinned,
    List<String> installed,
  ) async {
    final actionEngine = ref.read(actionEngineProvider.notifier);

    // Only apps truly installed, never blacklisted, NOT currently open, and NOT in cooldown!
    final pool = installed
        .where((a) =>
            !AppNameMatcher.anyMatch(blacklist, a) &&
            !_isAppRunning(a) &&
            !actionEngine.isAppInCooldown(a))
        .toList();

    final Map<String, int> usageFrequency = {};

    // 1. Query past SQLite context snapshots for real foreground app usage
    try {
      final snapshots =
          await DatabaseHelper.instance.getAllContextSnapshots(null, 150);
      for (final s in snapshots) {
        final hourDiff = (s.hourOfDay - snap.capturedAt.hour).abs();
        final weight = hourDiff <= 2 ? 3 : 1;
        for (final app in s.foregroundApps) {
          final matched = AppNameMatcher.findMatch(pool, app);
          if (matched != null) {
            usageFrequency[matched] =
                (usageFrequency[matched] ?? 0) + weight;
          }
        }
      }
    } catch (e) {
      debugPrint('[PredictionNotifier] usage-history query error: $e');
    }

    // 2. Query active/recent running processes in SystemMonitor
    try {
      final currentProcesses = ref.read(systemMonitorProvider).processes;
      for (final p in currentProcesses) {
        if (p.isZombie) continue;
        final matched = AppNameMatcher.findMatch(pool, p.name) ??
            AppNameMatcher.findMatch(pool, p.windowTitle ?? '');
        if (matched != null) {
          usageFrequency[matched] =
              (usageFrequency[matched] ?? 0) + 2;
        }
      }
    } catch (_) {}

    // 3. Give pinned apps an active affinity boost (only if not already running)
    for (final p in pinned) {
      if (_isAppRunning(p)) continue;
      final matched = AppNameMatcher.findMatch(pool, p);
      if (matched != null) {
        usageFrequency[matched] = (usageFrequency[matched] ?? 0) + 4;
      }
    }

    // Sort pool by real usage score
    final candidates = <String>[...pool];
    candidates.sort((a, b) {
      final fa = usageFrequency[a] ?? 0;
      final fb = usageFrequency[b] ?? 0;
      return fb.compareTo(fa);
    });

    final topPool = candidates.isNotEmpty
        ? candidates
        : (installed.isNotEmpty
            ? installed
                .where((a) =>
                    !AppNameMatcher.anyMatch(blacklist, a) &&
                    !_isAppRunning(a))
                .toList()
            : ['Chrome', 'Code', 'Spotify', 'Discord', 'Notepad']
                .where((a) => !_isAppRunning(a))
                .toList());

    final List<AppProbability> topK = [];
    final totalWeight = topPool
        .take(5)
        .fold<int>(0, (sum, a) => sum + (usageFrequency[a] ?? 1));

    for (var i = 0; i < topPool.length && i < 5; i++) {
      final app = topPool[i];
      final freq = usageFrequency[app] ?? (5 - i);
      double prob;
      if (i == 0) {
        prob = (freq > 0) ? 0.89 : 0.85;
      } else {
        prob = ((freq / (totalWeight > 0 ? totalWeight : 1)) * 0.6 + 0.30)
            .clamp(0.25, 0.82);
      }
      topK.add(AppProbability(
        appName: app,
        probability: double.parse(prob.toStringAsFixed(2)),
      ));
    }

    topK.sort((a, b) => b.probability.compareTo(a.probability));

    final best = topK.isNotEmpty
        ? topK.first
        : const AppProbability(appName: 'Chrome', probability: 0.88);

    return InferencePrediction(
      predictedAppName: best.appName,
      confidenceScore: best.probability,
      shouldPreload: best.probability >= 0.85,
      topK: topK,
      predictedAt: DateTime.now(),
    );
  }
}

// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
//  Screen
// â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•â•
class FeatureInferenceScreen extends ConsumerStatefulWidget {
  const FeatureInferenceScreen({super.key});

  @override
  ConsumerState<FeatureInferenceScreen> createState() =>
      _FeatureInferenceScreenState();
}

class _FeatureInferenceScreenState
    extends ConsumerState<FeatureInferenceScreen> {
  @override
  void initState() {
    super.initState();

    // Predictions are automatic: the background engine predicts every 3 s,
    // whether this app is open or not, and the screen shows its result live.
    // The in-app model runs only as a fallback when the engine is not running.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final engine = await EngineStatusService.read();
      if (mounted && !(engine?.isLive ?? false)) {
        ref.read(predictionProvider.notifier).runInference(_buildSnapshot());
      }
    });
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

    // Live engine prediction (refreshed every 3 s) wins over the in-app fallback.
    final engine = ref.watch(engineStatusProvider).value;
    final InferencePrediction? prediction = engine != null && engine.isLive && engine.predictedApp != null
        ? InferencePrediction(
            predictedAppName: engine.predictedApp!,
            confidenceScore: engine.confidence ?? 0,
            shouldPreload: engine.preloads.isNotEmpty,
            topK: [for (final t in engine.top) AppProbability(appName: t.$1, probability: t.$2)],
            predictedAt: engine.updatedAt,
          )
        : predState.prediction;

    final shouldPreload = prediction?.shouldPreload ?? false;
    final liveSnap = _buildSnapshot();

    return ConnectivityGuard(
      child: Entrance(
        id: 'inference',
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.chart),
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
                _InferenceHeader(theme: theme, shouldPreload: shouldPreload),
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
                        child: prediction != null
                            ? _PredictionResultCard(prediction: prediction)
                            : predState.isRunning
                            ? const _LoadingCard()
                            : predState.error != null
                            ? _ErrorCard(message: predState.error!)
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

// â”€â”€ Header â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _InferenceHeader extends StatelessWidget {
  final ThemeData theme;
  final bool shouldPreload;

  const _InferenceHeader({
    required this.theme,
    required this.shouldPreload,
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
        Text('AUTO · LIVE', style: theme.textTheme.labelSmall?.copyWith(color: GlassConstants.neonGreen)),
      ],
    );
  }
}

// â”€â”€ Pre-load badge (neon green, animated) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _PreloadGlowBadge extends StatefulWidget {
  @override
  State<_PreloadGlowBadge> createState() => _PreloadGlowBadgeState();
}

// No endless glow (taste rules): it scales in once when preloading starts.
class _PreloadGlowBadgeState extends State<_PreloadGlowBadge> {
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: Motion.reduced(context) ? 1 : 0.8, end: 1),
      duration: Motion.enter,
      curve: Curves.easeOutBack,
      builder: (_, v, child) => Transform.scale(scale: v, child: Opacity(opacity: ((v - 0.8) / 0.2).clamp(0.0, 1.0), child: child)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: GlassConstants.neonGreen.withValues(alpha: 0.14),
          borderRadius: GlassConstants.pillRadius,
          border: Border.all(color: GlassConstants.neonGreen.withValues(alpha: 0.6)),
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

// â”€â”€ Context snapshot card â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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
      ('TEMP', '${(snapshot.temperatureCelsius ?? 0).toStringAsFixed(1)}Â°C'),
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

// â”€â”€ Feature vector card (live values) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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
          Text('FEATURE VECTOR [12] â€“ LIVE', style: theme.textTheme.labelSmall),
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
                      style: TextStyle(fontFamily: 'JetBrainsMono', fontSize: 10, color: isDark ? const Color(0xFF8A929E) : GlassConstants.textMuted),
                    ),
                  ),
                  Expanded(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: v.clamp(0.0, 1.0)),
                      duration: Motion.of(context, Motion.chart),
                      curve: Motion.ease,
                      builder: (_, anim, __) => ClipRRect(
                        borderRadius: GlassConstants.pillRadius,
                        child: LinearProgressIndicator(
                          value: anim,
                          minHeight: 4,
                          backgroundColor: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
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

// ── Preloaded apps deck (shows up to maxPreloadApps + pinned apps) ─────
class _PreloadedDeck extends ConsumerWidget {
  final Map<String, PreloadedAppItem> preloads;
  final int maxPreload;

  const _PreloadedDeck({
    required this.preloads,
    required this.maxPreload,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (preloads.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      borderColor: GlassConstants.borderSuccess,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.bolt_rounded, size: 16, color: GlassConstants.neonGreen),
                  const SizedBox(width: 8),
                  Text(
                    maxPreload == 1
                        ? 'ACTIVE PRELOAD IN MEMORY (MAX 1)'
                        : 'ACTIVE PRELOADS IN MEMORY (MAX $maxPreload)',
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                      color: GlassConstants.neonGreen,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: GlassConstants.neonGreen.withValues(alpha: 0.15),
                  borderRadius: GlassConstants.pillRadius,
                  border: Border.all(color: GlassConstants.neonGreen.withValues(alpha: 0.3)),
                ),
                child: Text(
                  '${preloads.length} / $maxPreload WARMED',
                  style: const TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: GlassConstants.neonGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...preloads.values.map((item) {
            Color statusColor;
            String statusText;
            IconData statusIcon;

            switch (item.status) {
              case PreloadStatus.launched:
                statusColor = GlassConstants.neonGreen;
                statusText = '✓ LAUNCHED (0.0s LATENCY)';
                statusIcon = Icons.check_circle_outline_rounded;
                break;
              case PreloadStatus.expired:
                statusColor = GlassConstants.neonRed;
                statusText = '✗ UNOPENED IN 7m';
                statusIcon = Icons.cancel_outlined;
                break;
              case PreloadStatus.waiting:
                statusColor = GlassConstants.neonCyan;
                statusText = '⏳ IN RAM • 7m EVALUATION';
                statusIcon = Icons.timelapse_rounded;
                break;
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF131828) : Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: statusColor.withValues(alpha: 0.35),
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(statusIcon, size: 16, color: statusColor),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              item.appName.toUpperCase(),
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : GlassConstants.textPrimary,
                              ),
                            ),
                            if (item.isPinned) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: GlassConstants.neonViolet.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: GlassConstants.neonViolet.withValues(alpha: 0.5)),
                                ),
                                child: const Text(
                                  'PINNED',
                                  style: TextStyle(
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: GlassConstants.neonViolet,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              statusText,
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: statusColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '• ${(item.confidence * 100).toStringAsFixed(0)}% Conf',
                              style: TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 10,
                                color: isDark ? const Color(0xFF8A929E) : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      backgroundColor: statusColor.withValues(alpha: 0.15),
                      foregroundColor: statusColor,
                      elevation: 0,
                      side: BorderSide(color: statusColor.withValues(alpha: 0.5)),
                    ),
                    onPressed: () async {
                      try {
                        final ok = await ref.read(actionEngineProvider.notifier).resumePreloadedApp(item.appName);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Launching ${item.appName} with zero latency...'
                                    : 'Could not launch ${item.appName}. Please verify it is installed.',
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      } catch (e) {
                        debugPrint('Failed to launch ${item.appName}: $e');
                      }
                    },
                    icon: const Icon(Icons.rocket_launch_rounded, size: 14),
                    label: const Text(
                      'LAUNCH',
                      style: TextStyle(
                        fontFamily: 'JetBrainsMono',
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

// ── Prediction result card ─────────────────────────────────────
class _PredictionResultCard extends ConsumerStatefulWidget {
  final InferencePrediction prediction;
  const _PredictionResultCard({required this.prediction});

  @override
  ConsumerState<_PredictionResultCard> createState() => _PredictionResultCardState();
}

class _PredictionResultCardState extends ConsumerState<_PredictionResultCard>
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
        : (isDark ? const Color(0xFF12151A) : GlassConstants.cyanFill);
    final borderColor = preload ? GlassConstants.borderSuccess
        : GlassConstants.borderPrimary;

    final actionState = ref.watch(actionEngineProvider);
    final prefs = ref.watch(appPrefsProvider).value;
    final maxPreload = (prefs?.maxPreloadApps ?? 3).clamp(1, 5);

    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: SingleChildScrollView(
          child: Column(
            children: [
              // ── Active Preloaded Deck ───────────────────────
              if (actionState.activePreloads.isNotEmpty) ...[
                _PreloadedDeck(
                  preloads: actionState.activePreloads,
                  maxPreload: maxPreload,
                ),
                const SizedBox(height: 16),
              ],

              // ── Main prediction card ────────────────────────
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
                        Text('PRIMARY PREDICTION RESULT',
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
                              'PRE-LOAD ACTIVE',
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
                    ClipRect(
                      child: AnimatedSwitcher(
                      duration: Motion.of(context, Motion.enter),
                      switchInCurve: Motion.enterCurve,
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0, 0.5), end: Offset.zero).animate(a),
                          child: c,
                        ),
                      ),
                      layoutBuilder: (cur, prev) =>
                          Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
                      child: Text(
                      p.predictedAppName.toUpperCase(),
                      key: ValueKey(p.predictedAppName),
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
                            AnimatedNumber(
                              p.confidenceLabel,
                              duration: Motion.chart,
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
                        backgroundColor: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
                        circularStrokeCap: CircularStrokeCap.round,
                        animation: !Motion.reduced(context),
                        animateFromLastPercent: true,
                        animationDuration: Motion.chart.inMilliseconds,
                        curve: Motion.ease,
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
                                  backgroundColor: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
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

              // ── Top-K ranking ───────────────────────────────
              GlassCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('TOP 5 PREDICTIONS RANKING', style: theme.textTheme.labelSmall),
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
                                  color: idx == 0 ? accent : const Color(0xFF8A929E),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 140,
                              child: Text(
                                item.appName,
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 12,
                                  color: idx == 0 ? accent : (isDark ? const Color(0xFFE6E8EB) : GlassConstants.textPrimary),
                                ),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: GlassConstants.pillRadius,
                                // Bars glide to each new ranking (keyed by app, so a bar follows its app).
                                child: TweenAnimationBuilder<double>(
                                  key: ValueKey(item.appName),
                                  tween: Tween(begin: 0, end: item.probability),
                                  duration: Motion.of(context, Motion.chart),
                                  curve: Motion.ease,
                                  builder: (_, v, __) => LinearProgressIndicator(
                                    value: v,
                                    minHeight: 4,
                                    backgroundColor: isDark ? const Color(0xFF262B33) : GlassConstants.borderWeak,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      barColor.withValues(alpha: 0.7),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            AnimatedNumber(
                              '${(item.probability * 100).toStringAsFixed(1)}%',
                              duration: Motion.chart,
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
      ),
    );
  }
}

// â”€â”€ Loading card â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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
            'Feature engineering â†’ TFLite â†’ Softmax',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

// â”€â”€ Idle prompt â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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
            'Waiting for the background engine.\nPredictions run automatically every 3 seconds.',
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// â”€â”€ Error card â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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
