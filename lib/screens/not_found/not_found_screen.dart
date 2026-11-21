// ============================================================
//  screens/not_found/not_found_screen.dart
//  404 fallback screen shown by GoRouter's errorBuilder.
// ============================================================

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFF08090B),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 72,
              color: GlassConstants.neonRed,
            ),
            const SizedBox(height: 24),
            Text(
              '404',
              style: theme.textTheme.displayLarge?.copyWith(
                color: GlassConstants.neonRed,
                letterSpacing: 8,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'PAGE NOT FOUND',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: () => context.go('/dashboard'),
              icon: const Icon(Icons.home_rounded),
              label: const Text('BACK TO DASHBOARD'),
            ),
          ],
        ),
      ),
    );
  }
}
