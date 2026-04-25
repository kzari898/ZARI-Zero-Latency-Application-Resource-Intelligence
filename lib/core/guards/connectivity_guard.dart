// ============================================================
//  core/guards/connectivity_guard.dart
//  Wraps any cloud-dependent screen. Shows a GlassmorphicModal
//  when the device has no internet connectivity.
// ============================================================

import 'dart:ui';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/glass_constants.dart';

// ── Riverpod stream provider ──────────────────────────────────
final connectivityProvider =
StreamProvider<List<ConnectivityResult>>((ref) {
  return Connectivity().onConnectivityChanged;
});

// ── Guard widget ─────────────────────────────────────────────
class ConnectivityGuard extends ConsumerWidget {
  final Widget child;

  const ConnectivityGuard({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connectivity = ref.watch(connectivityProvider);

    return connectivity.when(
      data: (results) {
        final isOnline = results.any(
              (r) => r != ConnectivityResult.none,
        );
        if (!isOnline) {
          return Stack(
            children: [
              child,
              const _OfflineOverlay(),
            ],
          );
        }
        return child;
      },
      loading: () => child,
      error: (_, __) => child,
    );
  }
}

// ── Offline overlay modal ────────────────────────────────────
class _OfflineOverlay extends StatelessWidget {
  const _OfflineOverlay();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          color: GlassConstants.overlayBarrier,
          alignment: Alignment.center,
          child: _GlassmorphicOfflineModal(),
        ),
      ),
    );
  }
}

class _GlassmorphicOfflineModal extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: 420,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: GlassConstants.cardBackground,
        borderRadius: GlassConstants.largeRadius,
        border: Border.all(color: GlassConstants.borderDanger, width: 1.5),
        boxShadow: GlassConstants.dangerShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Icon
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: GlassConstants.redFill,
              shape: BoxShape.circle,
              border: Border.all(color: GlassConstants.borderDanger),
            ),
            child: const Icon(
              Icons.wifi_off_rounded,
              color: GlassConstants.neonRed,
              size: 36,
            ),
          ),
          const SizedBox(height: 24),

          // Title
          Text(
            'NO SIGNAL DETECTED',
            style: theme.textTheme.headlineMedium?.copyWith(
              color: GlassConstants.neonRed,
              letterSpacing: 4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),

          // Body
          Text(
            'Z.A.R.I. requires a network connection for cloud synchronisation. '
                'Please reconnect to resume operations.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: const Color(0xFFB0B3CC),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),

          // Status indicator
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: GlassConstants.redFill,
              borderRadius: GlassConstants.pillRadius,
              border: Border.all(color: GlassConstants.borderDanger),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PulseDot(color: GlassConstants.neonRed),
                const SizedBox(width: 8),
                Text(
                  'OFFLINE MODE',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: GlassConstants.neonRed,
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
            BoxShadow(color: widget.color.withValues(alpha: 0.6), blurRadius: 6),
          ],
        ),
      ),
    );
  }
}