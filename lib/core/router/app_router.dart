// ============================================================
//  core/router/app_router.dart
//  GoRouter config – all 9 module routes + transitions
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../screens/onboarding/onboarding_screen.dart';
import '../../screens/dashboard/dashboard_screen.dart';
import '../../screens/ram_manager/ram_manager_screen.dart';
import '../../screens/inference/feature_inference_screen.dart';
import '../../screens/zombie_detector/zombie_detector_screen.dart';
import '../../screens/safety_monitor/safety_monitor_screen.dart';
import '../../screens/profile/profile_screen.dart';
import '../../screens/logs/logs_screen.dart';
import '../../screens/settings/settings_screen.dart';
import '../../screens/not_found/not_found_screen.dart';
import '../../screens/shell/app_shell.dart';
import '../../services/auth_service.dart';

// ── Route name constants ──────────────────────────────────────
abstract final class AppRoutes {
  static const String onboarding  = '/onboarding';
  static const String dashboard   = '/dashboard';
  static const String ramManager  = '/ram-manager';
  static const String inference   = '/inference';
  static const String zombie      = '/zombie-detector';
  static const String safety      = '/safety-monitor';
  static const String profile     = '/profile';
  static const String logs        = '/logs';
  static const String settings    = '/settings';
}

// ── Provider ─────────────────────────────────────────────────
final appRouterProvider = Provider<GoRouter>((ref) {
  final authService = ref.watch(authServiceProvider);

  return GoRouter(
    initialLocation: AppRoutes.onboarding,
    debugLogDiagnostics: false,
    errorBuilder: (context, state) => const NotFoundScreen(),

    // ── Auth redirect guard ───────────────────────────────
    redirect: (context, state) {
      final isLoggedIn = authService.currentUser != null;
      final isOnboarding = state.matchedLocation == AppRoutes.onboarding;

      if (!isLoggedIn && !isOnboarding) return AppRoutes.onboarding;
      if (isLoggedIn  &&  isOnboarding) return AppRoutes.dashboard;
      return null;
    },

    routes: [
      // ── Onboarding (outside shell) ───────────────────────
      GoRoute(
        path: AppRoutes.onboarding,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const OnboardingScreen(),
        ),
      ),

      // ── Main shell with NavigationRail ───────────────────
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const DashboardScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.ramManager,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const RamManagerScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.inference,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const FeatureInferenceScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.zombie,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const ZombieDetectorScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.safety,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const SafetyMonitorScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.profile,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const ProfileScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.logs,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const LogsScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.settings,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const SettingsScreen(),
            ),
          ),
        ],
      ),
    ],
  );
});

// ── Fade + scale transition factory ──────────────────────────
CustomTransitionPage<void> _fadeScalePage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 350),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curvedAnim = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curvedAnim,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curvedAnim),
          child: child,
        ),
      );
    },
  );
}