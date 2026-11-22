// ============================================================
//  screens/zombie_detector/zombie_detector_screen.dart
//  Module 6 – Zombie Process Detector
//  Real process termination + SnackBar feedback + improved UI
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/glass_constants.dart';
import '../../models/ram_metrics.dart';
import '../../services/system_monitor.dart';
import '../../widgets/glass_card.dart';
import '../../core/motion/motion.dart';

class ZombieDetectorScreen extends ConsumerWidget {
  const ZombieDetectorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitor  = ref.watch(systemMonitorProvider);
    final zombies  = monitor.zombieProcesses;
    final notifier = ref.read(systemMonitorProvider.notifier);
    final theme    = Theme.of(context);
    final isDark   = theme.brightness == Brightness.dark;

    return Entrance(
      id: 'zombie',
      child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ───────────────────────────────────────
          // Removed Module Label
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'ZOMBIE DETECTOR',
                style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5),
              ),
              if (zombies.isNotEmpty) ...[
                const SizedBox(width: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF28141D) : GlassConstants.redFill,
                    borderRadius: GlassConstants.pillRadius,
                    border: Border.all(color: isDark ? GlassConstants.borderDanger.withValues(alpha: 0.5) : GlassConstants.borderDanger),
                  ),
                  child: AnimatedNumber(
                    '${zombies.length} DETECTED',
                    duration: Motion.chart,
                    style: const TextStyle(
                      fontFamily: 'JetBrainsMono',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: GlassConstants.neonRed,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              // Kill-all button
              if (zombies.isNotEmpty)
                ElevatedButton.icon(
                  onPressed: () async {
                    int killed = 0;
                    for (final z in zombies) {
                      final ok = await notifier.terminateProcess(z.pid);
                      if (ok) killed++;
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(killed == zombies.length
                              ? '✅ All $killed zombie(s) terminated.'
                              : '⚠️ Terminated $killed / ${zombies.length} zombies.'),
                          backgroundColor: killed > 0
                              ? GlassConstants.neonGreen.withValues(alpha: 0.9)
                              : GlassConstants.neonAmber.withValues(alpha: 0.9),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.clear_all_rounded, size: 16),
                  label: const Text('KILL ALL'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GlassConstants.neonRed,
                    foregroundColor: Colors.white,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            zombies.isEmpty
                ? 'No zombie processes detected on this scan.'
                : 'These processes are consuming resources without responding.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          // ── Info banner ──────────────────────────────────
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? GlassConstants.neonCyan.withValues(alpha: 0.12) : GlassConstants.cyanFill,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: isDark ? GlassConstants.neonCyan.withValues(alpha: 0.4) : GlassConstants.borderPrimary),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline_rounded,
                    size: 15, color: GlassConstants.neonCyan),
                const SizedBox(width: 10),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 10,
                          color: isDark ? const Color(0xFFE6E8EB) : const Color(0xFF007A99),
                          height: 1.6),
                      children: const [
                        TextSpan(
                            text: 'Zombie processes',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        TextSpan(
                            text: ' are apps with 0% CPU that have stopped responding (not just idle). '
                                'Normal running apps like Chrome or WhatsApp appear in the '),
                        TextSpan(
                            text: 'RAM Manager',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        TextSpan(text: ' screen, not here.'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Content ──────────────────────────────────────
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.enter),
              child: zombies.isEmpty
                ? _NoZombiesState()
                : ListView.separated(
                    itemCount: zombies.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    // A newly detected zombie slides in once.
                    itemBuilder: (_, i) => Entrance(
                      id: 'zombie-card:${zombies[i].pid}',
                      index: i,
                      child: _ZombieCard(
                      key: ValueKey(zombies[i].pid),
                      process: zombies[i],
                      onKill: () async {
                        final ok = await notifier.terminateProcess(zombies[i].pid);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(ok
                                  ? '✅ Terminated: ${zombies[i].name} (PID ${zombies[i].pid})'
                                  : '❌ Failed to terminate PID ${zombies[i].pid}. Try running as Administrator.'),
                              backgroundColor: ok
                                  ? GlassConstants.neonGreen.withValues(alpha: 0.9)
                                  : GlassConstants.neonRed.withValues(alpha: 0.9),
                            ),
                          );
                        }
                        return ok;
                      },
                    ),
                    ),
                  ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ── No zombies state ──────────────────────────────────────────
class _NoZombiesState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: Motion.reduced(context) ? 1 : 0.6, end: 1),
            duration: Motion.enter,
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              width: 96, height: 96,
              decoration: BoxDecoration(
                color: GlassConstants.neonGreen.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.verified_rounded, size: 52, color: GlassConstants.neonGreen),
            ),
          ),
          const SizedBox(height: 24),
          Text('ALL CLEAR',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: GlassConstants.neonGreen, letterSpacing: 4,
                  )),
          const SizedBox(height: 8),
          Text('No zombie processes detected.',
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 6),
          Text('System is running cleanly.',
              style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

// ── Zombie card ───────────────────────────────────────────────
class _ZombieCard extends StatefulWidget {
  final ProcessInfo process;
  final Future<bool> Function() onKill;
  const _ZombieCard({super.key, required this.process, required this.onKill});
  @override
  State<_ZombieCard> createState() => _ZombieCardState();
}

class _ZombieCardState extends State<_ZombieCard> {
  bool _killing = false;
  bool _gone = false;   // killed: the card shrinks away before the next scan drops it

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final name  = widget.process.name.trim().isNotEmpty
        ? widget.process.name.trim()
        : 'Unknown Process';

    return AnimatedSize(
      duration: Motion.of(context, Motion.enter),
      curve: Motion.ease,
      child: AnimatedOpacity(
      opacity: _gone ? 0 : 1,
      duration: Motion.of(context, Motion.panel),
      child: _gone ? const SizedBox(width: double.infinity) : GlassCard(
      borderColor: isDark ? GlassConstants.borderDanger.withValues(alpha: 0.5) : GlassConstants.borderDanger,
      backgroundColor: isDark ? const Color(0xFF28141D) : GlassConstants.redFill,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          // Bug icon
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              color: GlassConstants.neonRed.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.bug_report_rounded,
                color: GlassConstants.neonRed, size: 24),
          ),
          const SizedBox(width: 16),

          // Process info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? const Color(0xFFFF8595) : const Color(0xFF8B0000),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _InfoChip(label: 'PID', value: '${widget.process.pid}'),
                    const SizedBox(width: 8),
                    _InfoChip(
                      label: 'MEM',
                      value: '${widget.process.memoryMb.toStringAsFixed(0)} MB',
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Kill button
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.panel),
            child: _killing
              ? const SizedBox(
                  key: ValueKey('killing'),
                  width: 24, height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: GlassConstants.neonRed,
                  ),
                )
              : ElevatedButton(
                  onPressed: () async {
                    setState(() => _killing = true);
                    final ok = await widget.onKill();
                    if (mounted) setState(() { _killing = false; _gone = ok; });
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GlassConstants.neonRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('KILL',
                      style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5)),
                ),
          ),
        ],
      ),
      ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final String label, value;
  const _InfoChip({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFE5484D).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE5484D).withValues(alpha: 0.25)),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: isDark ? const Color(0xFFFF8595) : const Color(0xFF8B0000),
        ),
      ),
    );
  }
}
