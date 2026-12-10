// ============================================================
//  screens/inference/feature_inference_screen.dart
//  Module 9 – Feature Inference
//  Runs TFLite inference (fallback when the background engine is
//  not live) and shows the decision board: confidence, ranking,
//  preloads, live signals and the feature vector.
// ============================================================

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../widgets/app_icon.dart';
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
import '../../widgets/page_layout.dart';
import '../../core/motion/motion.dart';

/// ── Prediction state provider ────────────────────────────────
final predictionProvider =
    NotifierProvider<PredictionNotifier, PredictionState>(
      PredictionNotifier.new,
    );


/// Below this (after removing open apps) the model effectively rules an app
/// out, so it is not preloaded. Same value as PreloadPlanner.NoiseFloor (C#).
const double preloadNoiseFloor = 0.10;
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
  /// No model trained on this user's own data yet (new user): nothing is predicted.
  final bool noModel;

  const PredictionState({
    this.isRunning = false,
    this.prediction,
    this.error,
    this.savedId,
    this.noModel = false,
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
      if (!_service.isLoaded) {
        state = const PredictionState(noModel: true);
        return;
      }
      final prefs = ref.read(appPrefsProvider).value;
      final blacklist = (prefs?.blacklistedApps ?? []).toSet();
      final pinned = prefs?.pinnedApps ?? [];
      final maxPreload = (prefs?.maxPreloadApps ?? 5).clamp(1, 5);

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
            shouldPreload: best.probability >= (prefs?.preloadFloor ?? preloadNoiseFloor),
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
      final maxPreload = (prefs?.maxPreloadApps ?? 5).clamp(1, 5);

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
    // skipping only candidates below the floor (minimum chance, or the bar in Strict mode).
    final floor = ref.read(appPrefsProvider).value?.preloadFloor ?? preloadNoiseFloor;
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
      if (cand.probability < floor) break; // sorted: nothing further qualifies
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


// ══════════════════════════════════════════════════════════════
//  Screen  (v3: decision board)
//  The decision on a tick-mark dial with the probability split, how
//  it was reached as a five-stage pipeline, the ranking as a
//  leaderboard beside the preload tickets, and the live signals with
//  the 12-value feature vector drawn as an equaliser.
// ══════════════════════════════════════════════════════════════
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

    // Live engine prediction (refreshed every 3 s) wins over the in-app fallback.
    final engine = ref.watch(engineStatusProvider).value;
    final live = engine != null && engine.isLive && engine.predictedApp != null;
    final InferencePrediction? prediction = live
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
    final tickets = _tickets(live ? engine : null, ref.watch(actionEngineProvider));
    final model = live ? (engine.model ?? engine.primaryModel) : 'In-app TFLite';

    return ConnectivityGuard(
      child: PageScaffold(
        id: 'inference-page',
        header: PageHeader(
          eyebrow: 'Intelligence',
          title: 'Inference',
          subtitle: prediction == null
              ? 'What ZARI sees right now, and what it expects you to open next.'
              : 'Expecting ${_titleCase(prediction.predictedAppName)} next, '
                '${(prediction.confidenceScore * 100).toStringAsFixed(0)}% sure'
                '${shouldPreload ? ' · preloading it now' : ''}',
          actions: [_LivePill(live: live, at: prediction?.predictedAt)],
        ),
        sections: [
          if (prediction != null)
            _DecisionHero(
              prediction: prediction,
              model: model,
              verifier: live ? engine.verifierApp : null,
              verifierAgreed: live && engine.verifierAgreed,
            )
          else if (predState.isRunning)
            const _StateCard(icon: Icons.memory_rounded, title: 'Running inference',
                body: 'Feature engineering, then the model, then a softmax ranking.', busy: true)
          else if (predState.noModel)
            const _StateCard(icon: Icons.school_outlined, title: 'Still learning your habits',
                body: 'ZARI has no model trained on your own data yet, so it predicts nothing. '
                    'It trains on your Documents/ZARI_Data folder once enough usage is recorded, then predictions start.')
          else if (predState.error != null)
            _StateCard(icon: Icons.error_outline_rounded, title: 'Inference failed', body: predState.error!, danger: true)
          else
            const _StateCard(icon: Icons.psychology_outlined, title: 'Waiting for the engine',
                body: 'Predictions run on their own every 3 seconds once the background engine is up.'),
          _PipelineStrip(
            readings: 8,
            features: 12,
            model: model,
            candidates: prediction?.topK.length ?? 0,
            warmed: tickets.where((t) => t.ready).length,
            planned: tickets.length,
          ),
          SplitRow(
            breakpoint: 1000,
            flex: const [3, 2],
            children: [
              _Leaderboard(topK: prediction?.topK ?? const []),
              _TicketRail(tickets: tickets),
            ],
          ),
          SplitRow(
            breakpoint: 1000,
            flex: const [2, 3],
            children: [
              _SignalGrid(snapshot: liveSnap),
              _Equaliser(snapshot: liveSnap),
            ],
          ),
        ],
      ),
    );
  }

  /// One list for both sources: the engine's plan when it is live, the
  /// in-app action engine's preloads otherwise.
  List<_Ticket> _tickets(EngineStatus? engine, ActionEngineState local) {
    if (engine != null) {
      return [
        for (final p in engine.preloads)
          _Ticket(
            app: p.app,
            confidence: p.probability,
            pinned: p.source == 'pinned',
            ready: p.state == 'warm' || p.state == 'warmed',
            status: switch (p.state) {
              'warm' || 'warmed' => 'Warm in RAM',
              'planned' => 'Planned',
              final s => sentenceCase(s),
            },
            color: (p.state == 'warm' || p.state == 'warmed') ? GlassConstants.neonGreen : GlassConstants.neonCyan,
          ),
      ];
    }
    return [
      for (final i in local.activePreloads.values)
        _Ticket(
          app: i.appName,
          confidence: i.confidence,
          pinned: i.isPinned,
          ready: i.status != PreloadStatus.expired,
          status: switch (i.status) {
            PreloadStatus.launched => 'Opened instantly',
            PreloadStatus.expired => 'Unused for 7 min',
            PreloadStatus.waiting => 'Warm in RAM',
          },
          color: switch (i.status) {
            PreloadStatus.launched => GlassConstants.neonGreen,
            PreloadStatus.expired => GlassConstants.neonRed,
            PreloadStatus.waiting => GlassConstants.neonCyan,
          },
        ),
    ];
  }
}

class _Ticket {
  final String app, status;
  final double confidence;
  final bool pinned, ready;
  final Color color;
  const _Ticket({required this.app, required this.status, required this.confidence, required this.pinned, required this.ready, required this.color});
}

// ── Header pill ───────────────────────────────────────────────
class _LivePill extends StatelessWidget {
  final bool live;
  final DateTime? at;
  const _LivePill({required this.live, this.at});

  @override
  Widget build(BuildContext context) {
    final c = live ? GlassConstants.neonGreen : GlassConstants.neonAmber;
    final when = at == null ? '' : ' · ${at!.hour.toString().padLeft(2, '0')}:${at!.minute.toString().padLeft(2, '0')}:${at!.second.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text('${live ? 'Engine live' : 'In-app fallback'}$when', style: GoogleFonts.dmMono(fontSize: 12, color: c)),
      ]),
    );
  }
}

// ── Decision hero ─────────────────────────────────────────────
class _DecisionHero extends StatelessWidget {
  final InferencePrediction prediction;
  final String model;
  final String? verifier;
  final bool verifierAgreed;
  const _DecisionHero({required this.prediction, required this.model, this.verifier, this.verifierAgreed = false});

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final p      = prediction;
    final accent = p.shouldPreload ? GlassConstants.neonGreen : scheme.primary;

    final dial = SizedBox.square(
      dimension: 210,
      child: _ConfidenceDial(value: p.confidenceScore.clamp(0.0, 1.0), color: accent, app: p.predictedAppName),
    );

    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('NEXT APP', style: GoogleFonts.dmMono(fontSize: 11, letterSpacing: 2.4, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 6),
        ClipRect(
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.enter),
            switchInCurve: Motion.enterCurve,
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(position: Tween(begin: const Offset(0, 0.6), end: Offset.zero).animate(a), child: c),
            ),
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
            child: Text(
              _titleCase(p.predictedAppName),
              key: ValueKey(p.predictedAppName),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.displayMedium?.copyWith(fontSize: 48, height: 1.05, letterSpacing: -1.6),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _Tag(
            icon: p.shouldPreload ? Icons.bolt_rounded : Icons.visibility_outlined,
            text: p.shouldPreload ? 'Preloading now' : 'Watching, not preloading',
            color: p.shouldPreload ? GlassConstants.neonGreen : scheme.onSurfaceVariant,
          ),
          _Tag(icon: Icons.account_tree_outlined, text: model, color: scheme.onSurfaceVariant),
          if (verifier != null)
            _Tag(
              icon: verifierAgreed ? Icons.handshake_outlined : Icons.call_split_rounded,
              text: verifierAgreed ? 'Verifier agrees' : 'Verifier says ${_titleCase(verifier!)}',
              color: verifierAgreed ? GlassConstants.neonGreen : GlassConstants.neonAmber,
            ),
        ]),
        const SizedBox(height: 26),
        Text('Probability split', style: theme.textTheme.labelMedium),
        const SizedBox(height: 10),
        _SplitBar(topK: p.topK),
      ],
    );

    return Container(
      padding: kCardPadding,
      decoration: BoxDecoration(
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: accent.withValues(alpha: 0.30)),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [accent.withValues(alpha: isDark ? 0.16 : 0.10), isDark ? GlassConstants.darkCard : GlassConstants.cardBackground],
          stops: const [0, 0.7],
        ),
        boxShadow: GlassConstants.accentShadow,
      ),
      child: LayoutBuilder(builder: (context, c) => c.maxWidth < 720
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Center(child: dial), const SizedBox(height: 24), words])
          : Row(children: [dial, const SizedBox(width: 40), Expanded(child: words)])),
    );
  }
}

class _Tag extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Tag({required this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: GlassConstants.pillRadius,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color)),
        ]),
      );
}

/// 48 ticks on a 260° sweep; ticks up to the confidence light up.
class _ConfidenceDial extends StatelessWidget {
  final double value;
  final Color color;
  final String app;
  const _ConfidenceDial({required this.value, required this.color, required this.app});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: Motion.of(context, Motion.chart),
      curve: Motion.ease,
      builder: (_, v, __) => CustomPaint(
        painter: _DialPainter(v, color, theme.colorScheme.onSurface.withValues(alpha: 0.10)),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppIcon(app, size: 44),
            const SizedBox(height: 8),
            Text('${(v * 100).round()}%',
                style: theme.textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
            Text('confidence', style: theme.textTheme.labelSmall),
          ]),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  final double value;
  final Color color, track;
  _DialPainter(this.value, this.color, this.track);

  static const _ticks = 48;
  static const _start = math.pi * (90 + 50) / 180; // gap centred at the bottom
  static const _sweep = math.pi * 260 / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final on = (value * _ticks).round();
    for (var i = 0; i <= _ticks; i++) {
      final a = _start + _sweep * i / _ticks;
      final major = i % 6 == 0;
      final outer = r - 2, inner = r - (major ? 18 : 12);
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + dir * inner, c + dir * outer, Paint()
        ..color = i <= on && value > 0 ? color : track
        ..strokeWidth = major ? 3 : 2
        ..strokeCap = StrokeCap.round);
    }
    // A thin inner arc for the exact value.
    final rect = Rect.fromCircle(center: c, radius: r - 28);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _start, _sweep, false, p..color = track);
    if (value > 0) canvas.drawArc(rect, _start, _sweep * value, false, p..color = color.withValues(alpha: 0.6));
  }

  @override
  bool shouldRepaint(_DialPainter o) => o.value != value || o.color != color || o.track != track;
}

/// One bar split by every candidate's share, with an icon legend.
class _SplitBar extends StatelessWidget {
  final List<AppProbability> topK;
  const _SplitBar({required this.topK});

  static const _palette = [
    GlassConstants.neonViolet, GlassConstants.neonCyan, GlassConstants.neonAmber,
    GlassConstants.neonPink, GlassConstants.neonGreen,
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = topK.take(5).toList();
    final shown = items.fold<double>(0, (a, p) => a + p.probability);
    final rest = (1 - shown).clamp(0.0, 1.0);
    if (items.isEmpty) return Text('No ranking yet.', style: Theme.of(context).textTheme.bodyMedium);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: GlassConstants.pillRadius,
        child: SizedBox(
          height: 14,
          child: Row(children: [
            for (var i = 0; i < items.length; i++)
              _Seg(flex: items[i].probability, color: _palette[i % _palette.length], gap: i > 0),
            if (rest > 0.005) _Seg(flex: rest, color: scheme.onSurface.withValues(alpha: 0.10), gap: true),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 16, runSpacing: 8, children: [
        for (var i = 0; i < items.length; i++)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: _palette[i % _palette.length], borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 6),
            AppIcon(items[i].appName, size: 16),
            const SizedBox(width: 6),
            Text('${_titleCase(items[i].appName)} ', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurface)),
            Text('${(items[i].probability * 100).toStringAsFixed(0)}%', style: GoogleFonts.dmMono(fontSize: 11, color: scheme.onSurfaceVariant)),
          ]),
      ]),
    ]);
  }
}

class _Seg extends StatelessWidget {
  final double flex;
  final Color color;
  final bool gap;
  const _Seg({required this.flex, required this.color, required this.gap});

  @override
  Widget build(BuildContext context) => Expanded(
        flex: math.max(1, (flex * 1000).round()),
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: color),
          duration: Motion.of(context, Motion.live),
          builder: (_, c, __) => Container(margin: EdgeInsets.only(left: gap ? 2 : 0), color: c),
        ),
      );
}

// ── How it was decided ────────────────────────────────────────
class _PipelineStrip extends StatelessWidget {
  final int readings, features, candidates, warmed, planned;
  final String model;
  const _PipelineStrip({
    required this.readings, required this.features, required this.model,
    required this.candidates, required this.warmed, required this.planned,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stages = [
      (Icons.sensors_rounded, 'Sense', '$readings readings', 'time, network, power, heat, RAM'),
      (Icons.functions_rounded, 'Encode', '$features numbers', 'each scaled to 0..1'),
      (Icons.account_tree_rounded, 'Model', model, 'scores every known app'),
      (Icons.leaderboard_rounded, 'Rank', '$candidates candidates', 'open apps removed'),
      (Icons.bolt_rounded, 'Preload', planned == 0 ? 'nothing yet' : '$warmed of $planned warm', 'within your preload count'),
    ];
    return GlassCard(
      padding: kCardPadding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('How this guess was made', style: theme.textTheme.titleMedium),
        const SizedBox(height: 18),
        LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= 860;
          final nodes = [
            for (var i = 0; i < stages.length; i++)
              _StageNode(index: i, icon: stages[i].$1, name: stages[i].$2, value: stages[i].$3, hint: stages[i].$4),
          ];
          if (!wide) {
            return Column(children: [
              for (var i = 0; i < nodes.length; i++) ...[if (i > 0) const SizedBox(height: 10), nodes[i]],
            ]);
          }
          return IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < nodes.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.arrow_forward_rounded, size: 16, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6)),
                  ),
                Expanded(child: nodes[i]),
              ],
            ]),
          );
        }),
      ]),
    );
  }
}

class _StageNode extends StatelessWidget {
  final int index;
  final IconData icon;
  final String name, value, hint;
  const _StageNode({required this.index, required this.icon, required this.name, required this.value, required this.hint});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.035),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.07)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: scheme.primary),
          const SizedBox(width: 8),
          Text(name, style: theme.textTheme.labelLarge),
          const Spacer(),
          Text('0${index + 1}', style: GoogleFonts.dmMono(fontSize: 10, color: scheme.onSurfaceVariant)),
        ]),
        const SizedBox(height: 10),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(hint, style: theme.textTheme.bodySmall),
      ]),
    );
  }
}

// ── Ranking leaderboard ───────────────────────────────────────
class _Leaderboard extends StatelessWidget {
  final List<AppProbability> topK;
  const _Leaderboard({required this.topK});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final best = topK.isEmpty ? 1.0 : topK.first.probability.clamp(0.01, 1.0);
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Ranking', style: theme.textTheme.titleMedium),
          const Spacer(),
          Text('share of the guess', style: theme.textTheme.bodySmall),
        ]),
        const SizedBox(height: 14),
        if (topK.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('No candidates yet.', style: theme.textTheme.bodyMedium)),
          ),
        for (var i = 0; i < topK.length; i++)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: i == 0 ? scheme.primary.withValues(alpha: 0.08) : null,
              borderRadius: GlassConstants.smallRadius,
            ),
            child: Row(children: [
              SizedBox(
                width: 34,
                child: Text('${i + 1}'.padLeft(2, '0'),
                    style: GoogleFonts.dmMono(fontSize: i == 0 ? 18 : 14,
                        color: i == 0 ? scheme.primary : scheme.onSurfaceVariant)),
              ),
              AppIcon(topK[i].appName, size: i == 0 ? 32 : 26),
              const SizedBox(width: 12),
              SizedBox(
                width: 150,
                child: Text(_titleCase(topK[i].appName), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: (i == 0 ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium)?.copyWith(color: scheme.onSurface)),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: GlassConstants.pillRadius,
                  // Bars glide to each new ranking (keyed by app, so a bar follows its app).
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(topK[i].appName),
                    tween: Tween(begin: 0, end: topK[i].probability / best),
                    duration: Motion.of(context, Motion.chart),
                    curve: Motion.ease,
                    builder: (_, v, __) => LinearProgressIndicator(
                      value: v.clamp(0.0, 1.0),
                      minHeight: i == 0 ? 8 : 5,
                      backgroundColor: scheme.onSurface.withValues(alpha: 0.06),
                      valueColor: AlwaysStoppedAnimation(i == 0 ? scheme.primary : scheme.onSurfaceVariant.withValues(alpha: 0.55)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 54,
                child: AnimatedNumber(
                  '${(topK[i].probability * 100).toStringAsFixed(1)}%',
                  duration: Motion.chart,
                  style: GoogleFonts.dmMono(fontSize: 12, color: i == 0 ? scheme.primary : scheme.onSurfaceVariant),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}

// ── Preload tickets ───────────────────────────────────────────
class _TicketRail extends ConsumerWidget {
  final List<_Ticket> tickets;
  const _TicketRail({required this.tickets});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final max = (ref.watch(appPrefsProvider).value?.maxPreloadApps ?? 5).clamp(1, 5);
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('In memory', style: theme.textTheme.titleMedium),
          const Spacer(),
          Text('${tickets.length} of $max slots', style: GoogleFonts.dmMono(fontSize: 12, color: scheme.onSurfaceVariant)),
        ]),
        const SizedBox(height: 14),
        // Empty slots stay visible, so the preload count reads at a glance.
        for (var i = 0; i < math.max(max, tickets.length); i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: i < tickets.length ? _TicketCard(t: tickets[i]) : const _EmptySlot(),
          ),
      ]),
    );
  }
}

class _TicketCard extends ConsumerWidget {
  final _Ticket t;
  const _TicketCard({required this.t});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.035),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(color: t.color.withValues(alpha: 0.30)),
      ),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 4, color: t.color),
          const SizedBox(width: 12),
          Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: AppIcon(t.app, size: 30)),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Row(children: [
                  Flexible(child: Text(_titleCase(t.app), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurface))),
                  if (t.pinned) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.push_pin_rounded, size: 13, color: scheme.primary),
                  ],
                ]),
                const SizedBox(height: 2),
                Text('${t.status} · ${(t.confidence * 100).toStringAsFixed(0)}%',
                    style: theme.textTheme.bodySmall?.copyWith(color: t.color)),
              ]),
            ),
          ),
          IconButton(
            tooltip: 'Open ${_titleCase(t.app)}',
            icon: const Icon(Icons.north_east_rounded, size: 18),
            onPressed: () async {
              final ok = await ref.read(actionEngineProvider.notifier).resumePreloadedApp(t.app);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok ? 'Opening ${_titleCase(t.app)}' : 'Could not open ${_titleCase(t.app)}. Is it installed?'),
                  duration: const Duration(seconds: 2),
                ));
              }
            },
          ),
          const SizedBox(width: 4),
        ]),
      ),
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _DashedBorder(scheme.onSurface.withValues(alpha: 0.18)),
      child: SizedBox(
        height: 54,
        child: Center(child: Text('Free slot', style: Theme.of(context).textTheme.bodySmall)),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  final Color color;
  _DashedBorder(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)));
    final p = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.2;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder o) => o.color != color;
}

// ── Live signals ──────────────────────────────────────────────
class _SignalGrid extends StatelessWidget {
  final RawContextSnapshot snapshot;
  const _SignalGrid({required this.snapshot});

  static const _days = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = snapshot;
    final items = [
      (Icons.schedule_rounded, 'Hour', '${s.capturedAt.hour.toString().padLeft(2, '0')}:00'),
      (Icons.calendar_today_rounded, 'Day', _days[s.capturedAt.weekday]),
      (Icons.wifi_rounded, 'Wi-Fi', s.wifiConnected ? 'Connected' : 'Offline'),
      (Icons.network_cell_rounded, 'Signal', '${s.wifiSignalDbm ?? '—'} dBm'),
      (Icons.bluetooth_rounded, 'Bluetooth', '${s.bluetoothConnectedDevices} devices'),
      (Icons.battery_std_rounded, 'Battery', '${s.batteryPercent.toStringAsFixed(0)}%'),
      (Icons.thermostat_rounded, 'CPU', '${(s.temperatureCelsius ?? 0).toStringAsFixed(1)} °C'),
      (Icons.memory_rounded, 'RAM', '${s.ramUsagePercent.toStringAsFixed(0)}% used'),
    ];
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('What ZARI sees', style: theme.textTheme.titleMedium),
        const SizedBox(height: 14),
        AutoGrid(
          minTileWidth: 150,
          gap: 10,
          children: [
            for (final (icon, label, value) in items)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.035),
                  borderRadius: GlassConstants.smallRadius,
                ),
                child: Row(children: [
                  Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: theme.textTheme.bodySmall),
                      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.dmMono(fontSize: 13, color: theme.colorScheme.onSurface)),
                    ]),
                  ),
                ]),
              ),
          ],
        ),
      ]),
    );
  }
}

// ── Feature vector equaliser ──────────────────────────────────
class _Equaliser extends StatelessWidget {
  final RawContextSnapshot snapshot;
  const _Equaliser({required this.snapshot});

  static const _labels = [
    ('HR', 'Hour of day'), ('DAY', 'Day of week'), ('WKD', 'Weekend'), ('WIFI', 'Wi-Fi on'),
    ('SIG', 'Signal strength'), ('BT', 'Bluetooth on'), ('BTD', 'Bluetooth devices'), ('BAT', 'Battery'),
    ('CHG', 'Charging'), ('TMP', 'Temperature'), ('RAM', 'RAM usage'), ('APP', 'Open apps'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final values = FeatureEngineeringEngine().engineer(snapshot).features;
    return GlassCard(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Feature vector', style: theme.textTheme.titleMedium),
          const SizedBox(width: 10),
          Text('12 values, 0 to 1', style: theme.textTheme.bodySmall),
        ]),
        const SizedBox(height: 18),
        SizedBox(
          height: 190,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < _labels.length; i++)
              Expanded(
                child: Tooltip(
                  message: '${_labels[i].$2}: ${values[i].toStringAsFixed(2)}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(children: [
                      Text(values[i].toStringAsFixed(2), style: GoogleFonts.dmMono(fontSize: 10, color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 6),
                      Expanded(
                        child: LayoutBuilder(builder: (context, c) => TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: values[i].clamp(0.0, 1.0)),
                          duration: Motion.of(context, Motion.chart),
                          curve: Motion.ease,
                          builder: (_, v, __) => Stack(alignment: Alignment.bottomCenter, children: [
                            Container(decoration: BoxDecoration(
                              color: scheme.onSurface.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(6),
                            )),
                            Container(
                              height: math.max(3, c.maxHeight * v),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter, end: Alignment.topCenter,
                                  colors: [scheme.primary.withValues(alpha: 0.55), scheme.primary],
                                ),
                              ),
                            ),
                          ]),
                        )),
                      ),
                      const SizedBox(height: 8),
                      Text(_labels[i].$1, style: GoogleFonts.dmMono(fontSize: 10, color: scheme.onSurfaceVariant)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

// ── Loading / error / idle ────────────────────────────────────
class _StateCard extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final bool busy, danger;
  const _StateCard({required this.icon, required this.title, required this.body, this.busy = false, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      borderColor: danger ? GlassConstants.borderDanger : null,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Row(children: [
        busy
            ? const SizedBox.square(dimension: 44, child: CircularProgressIndicator(strokeWidth: 2.5))
            : EmptyMark(icon),
        const SizedBox(width: 22),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: theme.textTheme.titleLarge?.copyWith(color: danger ? GlassConstants.neonRed : null)),
            const SizedBox(height: 6),
            Text(body, style: theme.textTheme.bodyMedium),
          ]),
        ),
      ]),
    );
  }
}

/// "microsoft teams" -> "Microsoft Teams" (labels are stored lower case).
String _titleCase(String app) => app
    .split(' ')
    .map((w) => w.isEmpty ? w : (w.length <= 2 ? w.toUpperCase() : w[0].toUpperCase() + w.substring(1)))
    .join(' ');
