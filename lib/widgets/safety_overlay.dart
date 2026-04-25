// ============================================================
//  widgets/safety_overlay.dart
//  Global "Safety Protocol: Pre-loading Blocked" overlay.
//  Consumed by AppShell via Consumer<SystemMonitor>.
// ============================================================

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import '../core/constants/glass_constants.dart';

class SafetyProtocolOverlay extends StatelessWidget {
  final String message;
  const SafetyProtocolOverlay({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: false,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
          child: Container(
            color: Colors.black.withValues(alpha: 0.65),
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 24),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 40),
              padding: const EdgeInsets.symmetric(
                horizontal: 32,
                vertical: 16,
              ),
              decoration: BoxDecoration(
                color: GlassConstants.redFill,
                borderRadius: GlassConstants.pillRadius,
                border: Border.all(color: GlassConstants.borderDanger, width: 1.5),
                boxShadow: GlassConstants.dangerShadow,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.shield_rounded,
                    color: GlassConstants.neonRed,
                    size: 18,
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      message,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: GlassConstants.neonRed,
                        letterSpacing: 1,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}