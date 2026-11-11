// ============================================================
//  core/guards/connectivity_guard.dart
//  Graceful Connectivity Wrapper.
//  Keeps all local features completely accessible when offline,
//  showing a non-blocking floating status indicator with tap-for-info.
// ============================================================

import 'dart:ui';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/glass_constants.dart';
import '../../services/cloud_sync_manager.dart';

// ── Riverpod stream provider ──────────────────────────────────
final connectivityProvider = StreamProvider<List<ConnectivityResult>>((ref) {
  return Connectivity().onConnectivityChanged;
});

// ── Guard widget ─────────────────────────────────────────────
class ConnectivityGuard extends ConsumerWidget {
  final Widget child;

  const ConnectivityGuard({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(cloudSyncProvider);

    return Stack(
      children: [
        // Always render child — full app remains functional offline!
        child,

        // Non-blocking floating status pill when offline
        if (!syncState.isOnline)
          Positioned(
            top: 16,
            right: 24,
            child: _OfflineStatusPill(syncState: syncState),
          ),
      ],
    );
  }
}

// ── Floating Offline Status Pill ──────────────────────────────
class _OfflineStatusPill extends StatefulWidget {
  final CloudSyncState syncState;
  const _OfflineStatusPill({required this.syncState});

  @override
  State<_OfflineStatusPill> createState() => _OfflineStatusPillState();
}

class _OfflineStatusPillState extends State<_OfflineStatusPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: () => _showOfflineInfoDialog(context),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: _hovered
                ? GlassConstants.neonAmber.withValues(alpha: 0.18)
                : const Color(0xFF1C1A2E).withValues(alpha: 0.92),
            borderRadius: GlassConstants.pillRadius,
            border: Border.all(
              color: _hovered
                  ? GlassConstants.neonAmber
                  : GlassConstants.neonAmber.withValues(alpha: 0.5),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: GlassConstants.neonAmber.withValues(alpha: _hovered ? 0.35 : 0.15),
                blurRadius: _hovered ? 14 : 8,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _PulseDot(color: GlassConstants.neonAmber),
              const SizedBox(width: 8),
              Text(
                'OFFLINE MODE • SYNC PAUSED',
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: GlassConstants.neonAmber,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: GlassConstants.neonAmber,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showOfflineInfoDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => Consumer(
        builder: (ctx, ref, _) {
          final state = ref.watch(cloudSyncProvider);
          return BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              child: Container(
                width: 440,
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: const Color(0xFF14162B).withValues(alpha: 0.96),
                  borderRadius: GlassConstants.largeRadius,
                  border: Border.all(
                    color: GlassConstants.neonAmber.withValues(alpha: 0.6),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: GlassConstants.neonAmber.withValues(alpha: 0.2),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: GlassConstants.neonAmber.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: GlassConstants.neonAmber.withValues(alpha: 0.5),
                            ),
                          ),
                          child: const Icon(
                            Icons.cloud_off_rounded,
                            color: GlassConstants.neonAmber,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'OFFLINE MODE ACTIVE',
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2,
                                  color: GlassConstants.neonAmber,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Local features 100% functional',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white.withValues(alpha: 0.7),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Feature highlights
                    _InfoRow(
                      icon: Icons.check_circle_outline_rounded,
                      color: GlassConstants.neonGreen,
                      title: 'Local Intelligence Active',
                      desc: 'AI pre-loading, RAM Manager, Zombie Detector & Scheduler continue running locally.',
                    ),
                    const SizedBox(height: 12),
                    _InfoRow(
                      icon: Icons.save_outlined,
                      color: GlassConstants.neonCyan,
                      title: 'Zero Data Loss',
                      desc: 'Behavioral logs and snapshots are safely queued in local SQLite (${state.totalUnsynced} pending records).',
                    ),
                    const SizedBox(height: 12),
                    _InfoRow(
                      icon: Icons.autorenew_rounded,
                      color: GlassConstants.neonViolet,
                      title: 'Automatic Recovery Sync',
                      desc: 'When internet reconnects, ZARI automatically pushes all pending data to Firestore.',
                    ),

                    const SizedBox(height: 26),

                    // Action buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () {
                            Navigator.of(dialogCtx).pop();
                            ref.read(cloudSyncProvider.notifier).syncPendingData();
                          },
                          child: Text(
                            'Retry Sync',
                            style: TextStyle(
                              fontFamily: 'JetBrainsMono',
                              color: GlassConstants.neonCyan,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: GlassConstants.neonAmber,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(
                              borderRadius: GlassConstants.pillRadius,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 12,
                            ),
                          ),
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          child: const Text(
                            'Continue Offline',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String desc;

  const _InfoRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.desc,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.white.withValues(alpha: 0.6),
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Pulse dot ────────────────────────────────────────────────
class _PulseDot extends StatefulWidget {
  final Color color;
  const _PulseDot({required this.color});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: widget.color.withValues(alpha: 0.6),
              blurRadius: 6,
            ),
          ],
        ),
      ),
    );
  }
}