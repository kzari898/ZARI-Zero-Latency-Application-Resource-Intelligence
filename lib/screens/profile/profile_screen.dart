// ============================================================
//  screens/profile/profile_screen.dart
//  Module 2 – User Profile
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/glass_constants.dart';
import '../../services/firebase_service.dart';
import '../../widgets/glass_card.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final svc   = ref.watch(firebaseServiceProvider);
    final user  = svc.currentUser;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('MODULE 2', style: theme.textTheme.labelSmall),
          const SizedBox(height: 4),
          Text(
            'PROFILE',
            style: theme.textTheme.headlineLarge?.copyWith(letterSpacing: 5),
          ),
          const SizedBox(height: 32),
          GlassCard(
            padding: const EdgeInsets.all(28),
            child: Row(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    gradient: GlassConstants.cyanGradient,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    (user?.email?.isNotEmpty == true)
                        ? user!.email![0].toUpperCase()
                        : 'Z',
                    style: const TextStyle(
                      fontFamily: 'Rajdhani',
                      fontSize: 36,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF06070F),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.displayName ?? 'Z.A.R.I. User',
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        user?.email ?? 'Not signed in',
                        style: const TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 13,
                          color: GlassConstants.neonCyan,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => svc.signOut(),
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: const Text('SIGN OUT'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GlassConstants.neonRed,
                    foregroundColor: Colors.black,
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
