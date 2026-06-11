import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../widgets/glass_card.dart';

class PermissionsWizardScreen extends StatefulWidget {
  const PermissionsWizardScreen({super.key});

  @override
  State<PermissionsWizardScreen> createState() => _PermissionsWizardScreenState();
}

class _PermissionsWizardScreenState extends State<PermissionsWizardScreen> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;
  bool _isChecked = false;

  final List<Map<String, dynamic>> _permissions = [
    {
      'title': 'LOCATION ACCESS',
      'icon': Icons.location_on_rounded,
      'description': 'ZARI uses your location to provide contextual safety awareness and monitoring.',
      'permission': Permission.location,
    },
    {
      'title': 'NOTIFICATIONS',
      'icon': Icons.notifications_active_rounded,
      'description': 'We need notification access to alert you of critical events instantly.',
      'permission': Permission.notification,
    },
    {
      'title': 'BATTERY SAVER',
      'icon': Icons.battery_alert_rounded,
      'description': 'To continuously monitor your safety in the background, ZARI must bypass battery optimizations.',
      'permission': Permission.ignoreBatteryOptimizations,
    },
  ];

  Future<void> _requestCurrentPermission() async {
    if (!_isChecked) {
      context.push(AppRoutes.permissionsExplanation);
      return;
    }

    // If we are on Windows/Web, we simulate granting permissions to prevent crashing
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _nextPage();
      return;
    }

    final permission = _permissions[_currentIndex]['permission'] as Permission;
    final status = await permission.request();

    if (status.isGranted || status.isLimited) {
      _nextPage();
    } else {
      // Show an elegant warning if denied
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Permission is required to ensure your safety.', style: TextStyle(color: Colors.white)),
          backgroundColor: GlassConstants.neonRed.withValues(alpha: 0.8),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _nextPage() {
    if (_currentIndex < _permissions.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      // All permissions granted
      context.go(AppRoutes.profileSetup);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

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
              padding: EdgeInsets.zero,
              child: SizedBox(
                height: 480,
                child: PageView.builder(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(), // Prevent swiping manually
                  onPageChanged: (index) => setState(() {
                    _currentIndex = index;
                    _isChecked = false;
                  }),
                  itemCount: _permissions.length,
                  itemBuilder: (context, index) {
                    final p = _permissions[index];
                    return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            p['icon'],
                            size: 72,
                            color: GlassConstants.neonCyan,
                          ),
                          const SizedBox(height: 32),
                          Text(
                            p['title'],
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: GlassConstants.textPrimary,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            p['description'],
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: GlassConstants.textMuted,
                              height: 1.5,
                            ),
                          ),
                          const Spacer(),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Checkbox(
                                value: _isChecked,
                                onChanged: (v) => setState(() => _isChecked = v ?? false),
                                side: const BorderSide(color: GlassConstants.borderMedium),
                                activeColor: GlassConstants.neonCyan,
                              ),
                              Text(
                                'I agree to grant this permission',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: GlassConstants.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _requestCurrentPermission,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                              ),
                              child: const Text('CONTINUE'),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(
                              _permissions.length,
                              (dotIndex) => Container(
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                width: dotIndex == _currentIndex ? 24 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: dotIndex == _currentIndex 
                                      ? GlassConstants.neonCyan 
                                      : GlassConstants.borderWeak,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
