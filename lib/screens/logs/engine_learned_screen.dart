// ============================================================
//  screens/logs/engine_learned_screen.dart
//  "Engine learned" (opened from Behavioral logs): what the model
//  trained on this user's own data has learned – the model facts,
//  the apps it knows, and the app it expects at each time of day.
//  A new user has no model yet, so this shows "nothing learned".
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../models/context_snapshot.dart';
import '../../models/context_vector.dart';
import '../../services/app_prefs_service.dart';
import '../../services/context_collector_service.dart';
import '../../services/firebase_service.dart';
import '../../services/tflite_inference.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';

// The model must be loaded before it can be probed (null-safe: no model = new user).
final _modelProvider = FutureProvider.autoDispose<TFLiteInferenceService>((ref) async {
  final svc = ref.read(tfliteServiceProvider);
  if (!svc.isLoaded) await svc.loadModel();
  return svc;
});

// Latest snapshot: its Wi-Fi, battery and RAM are the context the model is asked about.
final _latestProvider = FutureProvider.autoDispose<ContextSnapshot?>((ref) async {
  final uid = ref.read(firebaseServiceProvider).currentUser?.uid;
  final all = await ContextCollectorService.instance.loadAllSnapshots(userId: uid);
  return all.isEmpty ? null : all.first;
});

class EngineLearnedScreen extends ConsumerWidget {
  const EngineLearnedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final svc = ref.watch(_modelProvider).value;
    final latest = ref.watch(_latestProvider).value;
    final prefs = ref.watch(appPrefsProvider).value;
    final info = prefs?.modelInfo;
    final learned = svc != null && svc.isLoaded;

    return PageScaffold(
      id: 'engine-learned',
      header: PageHeader(
        eyebrow: 'Monitor',
        title: 'Engine learned',
        subtitle: learned
            ? 'The habits the model learned from your own data in Documents/ZARI_Data.'
            : 'Nothing learned yet: ZARI predicts nothing until it has trained on your own usage.',
        actions: [
          OutlinedButton.icon(
            onPressed: () => context.go(AppRoutes.logs),
            icon: const Icon(Icons.arrow_back_rounded, size: 16),
            label: const Text('Behavioral logs'),
          ),
        ],
      ),
      sections: [
        if (!learned)
          const _NothingLearned()
        else ...[
          _ModelFacts(info: info, slots: prefs?.maxPreloadApps ?? 3, apps: svc.appLabels),
          _AppsKnown(apps: svc.appLabels),
          _DailyPattern(svc: svc, latest: latest),
        ],
      ],
    );
  }
}

class _NothingLearned extends StatelessWidget {
  const _NothingLearned();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const EmptyMark(Icons.school_outlined),
        const SizedBox(height: 24),
        Text('No model trained on your data yet', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(
          'ZARI keeps recording your app use. Once there is enough, the engine trains a model on it '
          'and this page fills with the habits it learned.',
          style: theme.textTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
      ]),
    );
  }
}

class _ModelFacts extends StatelessWidget {
  final ModelInfo? info;
  final int slots;
  final List<String> apps;
  const _ModelFacts({required this.info, required this.slots, required this.apps});

  @override
  Widget build(BuildContext context) {
    final facts = [
      ('Trained', info?.trainedAtLabel ?? '--'),
      ('Rows learned from', info?.datasetLabel ?? '--'),
      ('Apps known', '${apps.length}'),
      ('Next app in your $slots preloads', info?.preloadAccuracyLabel(slots) ?? '--'),
    ];
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Wrap(spacing: 32, runSpacing: 12, children: [
        for (final (label, value) in facts)
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(value, style: theme.textTheme.titleMedium),
          ]),
      ]),
    );
  }
}

class _AppsKnown extends StatelessWidget {
  final List<String> apps;
  const _AppsKnown({required this.apps});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Apps the model learned', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in apps)
            Chip(avatar: AppIcon(a, size: 16), label: Text(titleCaseApp(a), style: const TextStyle(fontSize: 12))),
        ]),
      ]),
    );
  }
}

/// Asks the model which app it expects at each time of day, on weekdays and
/// weekends. The other inputs come from the latest snapshot, so this shows
/// the habits the model has learned, not raw counts from the log.
class _DailyPattern extends StatelessWidget {
  final TFLiteInferenceService svc;
  final ContextSnapshot? latest;
  const _DailyPattern({required this.svc, required this.latest});

  // 3 Jan 2024 is a Wednesday, 6 Jan 2024 a Saturday; the model only sees hour and weekday.
  static const _days = [('Weekdays', 3), ('Weekends', 6)];
  static const _times = [('Early', 6), ('Morning', 9), ('Midday', 12), ('Afternoon', 15), ('Evening', 19), ('Night', 23)];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final l = latest;

    final tiles = <Widget>[];
    for (final (day, date) in _days) {
      for (final (time, hour) in _times) {
        final p = svc.predict(RawContextSnapshot(
          capturedAt: DateTime(2024, 1, date, hour),
          wifiConnected: l?.wifiConnected ?? true,
          wifiSignalDbm: l?.wifiSignalDbm ?? -60,
          bluetoothEnabled: l?.bluetoothEnabled ?? false,
          bluetoothConnectedDevices: l?.bluetoothDeviceCount ?? 0,
          batteryPercent: l?.batteryPercent ?? 80,
          isCharging: l?.isCharging ?? true,
          temperatureCelsius: l?.cpuTemperatureCelsius ?? 50,
          ramUsagePercent: l?.ramUsagePercent ?? 50,
          activeAppCount: l?.foregroundApps.length ?? 3,
        ));
        if (p == null) continue;
        final next = p.topK.length > 1 ? p.topK[1] : null;
        tiles.add(SizedBox(
          width: 200,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: GlassConstants.borderWeak),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$day · $time (${hour.toString().padLeft(2, '0')}:00)', style: TextStyle(fontSize: 10, color: muted)),
              const SizedBox(height: 8),
              Row(children: [
                AppIcon(p.predictedAppName, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(titleCaseApp(p.predictedAppName),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                ),
                Text('${(p.confidenceScore * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GlassConstants.neonViolet)),
              ]),
              if (next != null) ...[
                const SizedBox(height: 4),
                Text('then ${titleCaseApp(next.appName)} ${(next.probability * 100).toStringAsFixed(0)}%',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: muted)),
              ],
            ]),
          ),
        ));
      }
    }
    if (tiles.isEmpty) return const SizedBox.shrink();

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Your day, as the model sees it', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('The app the model expects at each time of day, with your latest Wi-Fi, battery and RAM.',
            style: TextStyle(fontSize: 11, color: muted)),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, children: tiles),
      ]),
    );
  }
}

/// Same display rule as the inference screen: "vs code" -> "VS Code".
String titleCaseApp(String app) => app
    .split(' ')
    .map((w) => w.isEmpty ? w : (w.length <= 2 ? w.toUpperCase() : w[0].toUpperCase() + w.substring(1)))
    .join(' ');
