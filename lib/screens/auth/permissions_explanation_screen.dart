import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../widgets/glass_card.dart';

class PermissionsExplanationScreen extends StatelessWidget {
  const PermissionsExplanationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      backgroundColor: GlassConstants.scaffoldBg,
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
                  const Icon(
                    Icons.admin_panel_settings_rounded,
                    size: 64,
                    color: GlassConstants.neonAmber,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'PERMISSIONS REQUIRED',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: GlassConstants.textPrimary,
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
                      child: const Text('TAP TO RETRY'),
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
