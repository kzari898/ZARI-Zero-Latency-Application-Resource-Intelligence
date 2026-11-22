// ============================================================
//  screens/welcome/welcome_screen.dart
//  ZARI – welcome page v3
//  Says what ZARI does in one line, one main action, flat ground.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/engine_pipeline_flow.dart';
import '../../core/motion/motion.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 880;
            final content = wide
                ? const Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 6, child: _Pitch()),
                      SizedBox(width: 56),
                      Expanded(flex: 4, child: Entrance(id: 'welcome', index: 7, child: _ActionCard())),
                    ],
                  )
                : const Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [_Pitch(), SizedBox(height: 32), Entrance(id: 'welcome', index: 7, child: _ActionCard())],
                  );

            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: wide ? 48 : 20, vertical: 40),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  // The parts arrive in order (logo, headline line by line, text, chips,
                  // the demo, the action); rests at once under reduced motion.
                  child: content,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ── Left: what ZARI is ────────────────────────────────────────
class _Pitch extends StatelessWidget {
  const _Pitch();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Entrance(
          id: 'welcome',
          child: Row(children: [
            const _LogoMark(),
            const SizedBox(width: 12),
            Text('ZARI', style: theme.textTheme.headlineSmall),
          ]),
        ),
        const SizedBox(height: 40),
        // Each headline line rises out of its own mask.
        for (final (i, line) in const ['Your next app, loaded', 'before you open it.'].indexed)
          ClipRect(
            child: Entrance(
              id: 'welcome', index: 1 + i, rise: 48,
              child: Text(line, style: theme.textTheme.displayMedium),
            ),
          ),
        const SizedBox(height: 16),
        Entrance(id: 'welcome', index: 4, child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            'ZARI learns which app you reach for next, preloads it into memory, '
            'and backs off when your PC passes 75 °C or the battery runs low.',
            style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant, fontSize: 16),
          ),
        )),
        const SizedBox(height: 28),
        const Entrance(id: 'welcome', index: 5, child: Wrap(
          spacing: 8, runSpacing: 8,
          children: [
            _Chip(icon: Icons.psychology_rounded,   label: 'Next-app prediction'),
            _Chip(icon: Icons.memory_rounded,       label: 'RAM preloading'),
            _Chip(icon: Icons.shield_rounded,       label: 'Heat and battery guard'),
            _Chip(icon: Icons.eco_rounded,          label: 'Green Mode'),
            _Chip(icon: Icons.schedule_rounded,     label: 'Quiet hours'),
          ],
        )),
        const SizedBox(height: 28),
        Entrance(
          id: 'welcome', index: 6,
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: const _DemoFlow()),
        ),
      ],
    );
  }
}

/// The page's moment: what ZARI does, as the dashboard's pipeline with a pulse
/// running through it every 3.2 s (still under reduced motion).
class _DemoFlow extends StatefulWidget {
  const _DemoFlow();
  @override
  State<_DemoFlow> createState() => _DemoFlowState();
}

class _DemoFlowState extends State<_DemoFlow> {
  Timer? _timer;
  int _tick = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    _timer = Motion.reduced(context)
        ? null
        : Timer.periodic(Motion.loop, (_) => setState(() => _tick++));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EnginePipelineFlow(
        tick: _tick,
        live: true,
        stages: const [
          PipelineStage(icon: Icons.sensors_rounded, label: 'Context', detail: 'apps, time, Wi-Fi', color: GlassConstants.neonCyan),
          PipelineStage(icon: Icons.psychology_rounded, label: 'Prediction', detail: 'your next app', color: GlassConstants.neonViolet),
          PipelineStage(icon: Icons.bolt_rounded, label: 'Preload', detail: 'files into RAM', color: GlassConstants.neonAmber),
          PipelineStage(icon: Icons.rocket_launch_rounded, label: 'Ready', detail: 'opens fast', color: GlassConstants.neonGreen),
        ],
      );
}

// ── Right: the one action ─────────────────────────────────────
class _ActionCard extends StatelessWidget {
  const _ActionCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      padding: const EdgeInsets.all(32),
      borderRadius: GlassConstants.largeRadius,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Get started', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text('Sign in to your account or create a new one.',
              style: theme.textTheme.bodyMedium),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => context.go(AppRoutes.signIn),
              icon: const Icon(Icons.login_rounded, size: 18),
              label: const Text('Sign in'),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.go(AppRoutes.createAccount),
              icon: const Icon(Icons.person_add_rounded, size: 18),
              label: const Text('Create account'),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 14, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Sign-in is handled by Firebase Authentication.',
                    style: theme.textTheme.bodySmall),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Logo mark ─────────────────────────────────────────────────
class _LogoMark extends StatelessWidget {
  const _LogoMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40, height: 40,
      decoration: BoxDecoration(
        color: GlassConstants.neonViolet,
        borderRadius: GlassConstants.defaultRadius,
      ),
      alignment: Alignment.center,
      child: Text(
        'Z',
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white),
      ),
    );
  }
}

// ── Feature chip ──────────────────────────────────────────────
class _Chip extends StatelessWidget {
  final IconData icon;
  final String   label;
  const _Chip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: GlassConstants.pillRadius,
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.primary),
          const SizedBox(width: 8),
          Text(label, style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    );
  }
}
