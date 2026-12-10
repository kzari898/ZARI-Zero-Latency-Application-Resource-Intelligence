// ============================================================
//  screens/logs/engine_learned_screen.dart
//  "Engine learned" (opened from Behavioral logs): what the engine's
//  model, trained on this user's own data, has learned – the model
//  facts, the apps it knows, and the app it expects at each time of
//  day. Read from Documents\ZARI_Data\learned.json, written by the
//  engine (ZariBackend/LearnedHabits.cs) for each new model and hourly.
//  A new user has no model yet, so this shows "nothing learned".
// ============================================================

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/app_prefs_service.dart';
import '../../services/zari_data_dir.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/page_layout.dart';

/// learned.json from the engine; null = no model trained on this user's data yet.
final _learnedProvider = FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  try {
    final f = await zariDataFile('learned.json');
    if (!await f.exists()) return null;
    final doc = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    return (doc['apps'] as List?)?.isNotEmpty == true ? doc : null;
  } catch (_) {
    return null;   // unreadable file: treat as nothing learned
  }
});

class EngineLearnedScreen extends ConsumerWidget {
  const EngineLearnedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(_learnedProvider).value;
    final prefs = ref.watch(appPrefsProvider).value;
    final apps = [for (final a in (doc?['apps'] as List? ?? const [])) '$a'];

    return PageScaffold(
      id: 'engine-learned',
      header: PageHeader(
        eyebrow: 'Monitor',
        title: 'Engine learned',
        subtitle: doc != null
            ? 'The habits the engine learned from your own data in Documents/ZARI_Data.'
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
        if (doc == null)
          const _NothingLearned()
        else ...[
          _ModelFacts(info: prefs?.modelInfo, slots: prefs?.maxPreloadApps ?? 5, apps: apps,
              usesHistory: doc['uses_history'] == true),
          _AppsKnown(apps: apps),
          _DailyPattern(doc: doc),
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
  final bool usesHistory;
  const _ModelFacts({required this.info, required this.slots, required this.apps, required this.usesHistory});

  @override
  Widget build(BuildContext context) {
    final facts = [
      ('Trained', info?.trainedAtLabel ?? '--'),
      ('Rows learned from', info?.datasetLabel ?? '--'),
      ('Apps known', '${apps.length}'),
      ('Next app in your $slots preloads', info?.preloadAccuracyLabel(slots) ?? '--'),
      ('Inputs', usesHistory ? 'Time, device state + last 2 apps' : 'Time and device state'),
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

/// The app the engine's model expects at each time of day, on weekdays and
/// weekends, in the context the engine last saw (Wi-Fi, battery, RAM, last apps).
/// The engine asks its real model (LearnedHabits.cs), so this shows learned
/// habits, not raw counts from the log.
class _DailyPattern extends StatelessWidget {
  final Map<String, dynamic> doc;
  const _DailyPattern({required this.doc});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    final tiles = <Widget>[];
    for (final c in (doc['cells'] as List? ?? const []).cast<Map<String, dynamic>>()) {
      final top = (c['top'] as List? ?? const []).cast<Map<String, dynamic>>();
      if (top.isEmpty) continue;
      final app = '${top[0]['app']}';
      final p = (top[0]['p'] as num).toDouble();
      final next = top.length > 1 ? top[1] : null;
      final hour = (c['hour'] as num).toInt();
      tiles.add(SizedBox(
        width: 200,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: GlassConstants.smallRadius,
            border: Border.all(color: GlassConstants.borderWeak),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c['day']} · ${c['time']} (${hour.toString().padLeft(2, '0')}:00)', style: TextStyle(fontSize: 10, color: muted)),
            const SizedBox(height: 8),
            Row(children: [
              AppIcon(app, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(titleCaseApp(app), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
              ),
              Text('${(p * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: GlassConstants.neonViolet)),
            ]),
            if (next != null) ...[
              const SizedBox(height: 4),
              Text('then ${titleCaseApp('${next['app']}')} ${(((next['p'] as num).toDouble()) * 100).toStringAsFixed(0)}%',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: muted)),
            ],
          ]),
        ),
      ));
    }
    if (tiles.isEmpty) return const SizedBox.shrink();

    final history = doc['uses_history'] == true;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Your day, as the model sees it', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
            history
                ? 'The app the model expects at each time of day, with your latest Wi-Fi, battery, RAM and last apps '
                    '(${titleCaseApp('${doc['prev_app']}')}, ${titleCaseApp('${doc['prev_app_2']}')}).'
                : 'The app the model expects at each time of day, with your latest Wi-Fi, battery and RAM.',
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
