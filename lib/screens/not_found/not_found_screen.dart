// ============================================================
//  screens/not_found/not_found_screen.dart
//  404 fallback screen shown by GoRouter's errorBuilder.
// ============================================================

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/app_icon.dart';

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyMark(Icons.explore_off_outlined),
              const SizedBox(height: 28),
              Text('This page wandered off', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text("The link points somewhere ZARI doesn't have. Your data is fine.",
                  style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: () => context.go('/dashboard'),
                icon: const Icon(Icons.home_rounded, size: 18),
                label: const Text('Back to dashboard'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
