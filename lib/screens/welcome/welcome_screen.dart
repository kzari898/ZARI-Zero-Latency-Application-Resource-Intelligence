// ============================================================
//  screens/welcome/welcome_screen.dart
//  ZARI – welcome page v4
//  The app's first screen: brand panel with the one-line pitch,
//  and the two ways in.
// ============================================================

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../widgets/auth_split_layout.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AuthSplitLayout(
      headline: 'Your next app, loaded before you open it.',
      body: 'ZARI learns which app you reach for next, preloads it into memory, '
          'and backs off when your PC passes 75 °C or the battery runs low.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthHeader(
            title: 'Get started',
            subtitle: 'Sign in to pick up where you left off, or create an account in two minutes.',
          ),
          ElevatedButton(
            onPressed: () => context.go(AppRoutes.signIn),
            style: ElevatedButton.styleFrom(minimumSize: const Size(0, 50)),
            child: const Text('Sign in'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => context.go(AppRoutes.createAccount),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
            child: const Text('Create an account'),
          ),
          const SizedBox(height: 32),
          for (final (icon, text) in const [
            (Icons.psychology_outlined, 'Predicts your next app from time, place and habit'),
            (Icons.memory_outlined,     'Preloads it only when there is RAM to spare'),
            (Icons.shield_outlined,     'Backs off on heat, low battery and quiet hours'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(children: [
                Container(
                  width: 30, height: 30,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
              ]),
            ),
        ],
      ),
    );
  }
}
