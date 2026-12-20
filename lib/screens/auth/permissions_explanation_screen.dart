import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../widgets/app_icon.dart';
import '../../core/constants/glass_constants.dart';
import '../../widgets/glass_card.dart';

class PermissionsExplanationScreen extends StatelessWidget {
  const PermissionsExplanationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: GlassCard(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const EmptyMark(Icons.lock_outline_rounded),
                  const SizedBox(height: 24),
                  Text(
                    'Permissions needed',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: isDark ? const Color(0xFFF2F2F2) : GlassConstants.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'ZARI requires Notification access to alert you of critical events, Location access for contextual awareness, and Battery Optimization bypass to monitor system safety continuously in the background.\n\nPlease accept these permissions to proceed.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => context.pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: GlassConstants.neonAmber,
                        foregroundColor: Colors.black,
                      ),
                      child: const Text('Try again'),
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
