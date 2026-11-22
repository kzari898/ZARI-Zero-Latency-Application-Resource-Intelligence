// ============================================================
//  core/router/app_router.dart
//  GoRouter config – all 11 module routes + transitions
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';

import '../../screens/opening/video_opening_screen.dart';
import '../../screens/welcome/welcome_screen.dart';
import '../../screens/onboarding/onboarding_screen.dart';
import '../../screens/auth/create_account_screen.dart';
import '../../screens/auth/permissions_wizard_screen.dart';
import '../../screens/auth/permissions_explanation_screen.dart';
import '../../screens/auth/forgot_password_screen.dart';
import '../../screens/profile/profile_onboarding.dart';
import '../../screens/dashboard/dashboard_screen.dart';
import '../../screens/ram_manager/ram_manager_screen.dart';
import '../../screens/inference/feature_inference_screen.dart';
import '../../screens/zombie_detector/zombie_detector_screen.dart';
import '../../screens/safety_monitor/safety_monitor_screen.dart';
import '../../screens/profile/profile_screen.dart';
import '../../screens/logs/logs_screen.dart';
import '../../screens/settings/settings_screen.dart';
import '../../screens/settings/account_security_screen.dart';
import '../../screens/green_mode/green_mode_screen.dart';
import '../../screens/scheduler/scheduler_screen.dart';
import '../../screens/not_found/not_found_screen.dart';
import '../../screens/shell/app_shell.dart';
import '../../screens/chatbot/chatbot_screen.dart';
import '../../services/auth_service.dart';
import '../motion/motion.dart';

class _GoRouterRefreshStream extends ChangeNotifier {
  _GoRouterRefreshStream(Stream<dynamic> stream) {
    _sub = stream.asBroadcastStream().listen((_) => notifyListeners());
  }

  late final StreamSubscription<dynamic> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

// ── Route name constants ─────────────────────────────────────────────
abstract final class AppRoutes {
  static const String opening        = '/opening';
  static const String welcome        = '/welcome';
  static const String signIn         = '/sign-in';
  static const String createAccount  = '/create-account';
  static const String forgotPassword = '/forgot-password';
  static const String permissions    = '/permissions';
  static const String permissionsExplanation = '/permissions-explanation';
  static const String profileSetup   = '/profile-setup';
  static const String dashboard      = '/dashboard';
  static const String ramManager     = '/ram-manager';
  static const String inference      = '/inference';
  static const String zombie         = '/zombie-detector';
  static const String safety         = '/safety-monitor';
  static const String logs           = '/logs';
  static const String greenMode      = '/green-mode';
  static const String scheduler      = '/scheduler';
  static const String profile        = '/profile';
  static const String settings       = '/settings';
  static const String accountSecurity = '/settings/account-security';
  static const String chatbot        = '/chatbot';
}

// ── Provider ─────────────────────────────────────────────────
final appRouterProvider = Provider<GoRouter>((ref) {
  final authService = ref.watch(authServiceProvider);
  final refresh = _GoRouterRefreshStream(authService.authStateChanges);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: AppRoutes.opening,
    debugLogDiagnostics: false,
    errorBuilder: (context, state) => const NotFoundScreen(),
    refreshListenable: refresh,

    // ── Auth redirect guard ──────────────────────────────────────────
    redirect: (context, state) {
      final user        = authService.currentUser;
      final isLoggedIn  = user != null;
      // An account only counts once its email link has been clicked; this is
      // what proves the address is real and belongs to the user.
      final isVerified  = isLoggedIn && user.emailVerified;
      final loc         = state.matchedLocation;

      // Routes accessible without a verified account
      final authAllowed = loc == AppRoutes.opening ||
          loc == AppRoutes.welcome ||
          loc == AppRoutes.signIn ||
          loc == AppRoutes.createAccount ||
          loc == AppRoutes.forgotPassword ||
          loc == AppRoutes.permissions ||
          loc == AppRoutes.permissionsExplanation;

      // 1. Guest trying to reach a protected route (incl. profile setup) → welcome
      if (!isLoggedIn && !authAllowed) return AppRoutes.welcome;

      // 2. Signed in but email NOT verified (e.g. app restarted after sign-up with
      //    an unclicked link) → sign-in, which explains and offers a resend.
      if (isLoggedIn && !isVerified && !authAllowed) return AppRoutes.signIn;

      // 3. Verified user sitting on opening, welcome, or sign-in → dashboard
      if (isVerified && (loc == AppRoutes.opening || loc == AppRoutes.signIn || loc == AppRoutes.welcome)) {
        return AppRoutes.dashboard;
      }

      // Never prematurely hijack active onboarding or account creation
      return null;
    },

    routes: [
      // ── Opening Video Screen (outside shell) ─────────────
      GoRoute(
        path: AppRoutes.opening,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const VideoOpeningScreen(),
        ),
      ),

      // ── Welcome/Auth (outside shell) ─────────────────────
      GoRoute(
        path: AppRoutes.welcome,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const WelcomeScreen(),
        ),
      ),

      GoRoute(
        path: AppRoutes.signIn,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const OnboardingScreen(),
        ),
      ),

      GoRoute(
        path: AppRoutes.createAccount,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const CreateAccountScreen(),
        ),
      ),

      GoRoute(
        path: AppRoutes.forgotPassword,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const ForgotPasswordScreen(),
        ),
      ),

      GoRoute(
        path: AppRoutes.profileSetup,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const ProfileOnboardingScreen(),
        ),
      ),

      GoRoute(
        path: AppRoutes.permissions,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const PermissionsWizardScreen(),
        ),
      ),

      GoRoute(
        path: AppRoutes.permissionsExplanation,
        pageBuilder: (context, state) => _fadeScalePage(
          key: state.pageKey,
          child: const PermissionsExplanationScreen(),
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
            path: AppRoutes.logs,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const LogsScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.greenMode,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const GreenModeScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.scheduler,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const SchedulerScreen(),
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
            path: AppRoutes.settings,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const SettingsScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.accountSecurity,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const AccountSecurityScreen(),
            ),
          ),
          GoRoute(
            path: AppRoutes.chatbot,
            pageBuilder: (context, state) => _fadeScalePage(
              key: state.pageKey,
              child: const ChatbotScreen(),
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
    transitionDuration: Motion.slide,
    reverseTransitionDuration: Motion.hoverIn,
    // Shared-axis style: the new page fades in while rising 8 px (a scale read as a zoom on desktop).
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (Motion.reduced(context)) return child;
      final t = CurvedAnimation(parent: animation, curve: Motion.enterCurve);
      return FadeTransition(
        opacity: t,
        child: AnimatedBuilder(
          animation: t,
          child: child,
          builder: (_, c) => Transform.translate(offset: Offset(0, (1 - t.value) * 8), child: c),
        ),
      );
    },
  );
}