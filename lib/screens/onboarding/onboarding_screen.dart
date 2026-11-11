// ============================================================
//  screens/onboarding/onboarding_screen.dart
//  Module 0 – Onboarding / Auth gate.
//  Shown when the user is not logged in.
// ============================================================

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/auth_email_service.dart';
import '../../services/firebase_service.dart';
import '../../services/profile_service.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _emailCtrl    = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isLoading = false;
  bool _isResending = false;
  bool _showResend = false;
  String? _error;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleUnverifiedSession());
  }

  /// The router sends signed-in but unverified users here. Refresh first
  /// (the link may have been clicked since the app cached the flag); if the
  /// email is still unverified, sign out and explain.
  Future<void> _handleUnverifiedSession() async {
    final svc = ref.read(firebaseServiceProvider);
    final user = svc.currentUser;
    if (user == null) return;
    bool verified = false;
    try {
      verified = await svc.isCurrentEmailVerified();
    } catch (_) {/* offline: treat as unverified */}
    if (!mounted) return;
    if (verified) {
      ref.invalidate(profileServiceProvider);
      context.go(AppRoutes.dashboard);
      return;
    }
    final email = user.email ?? '';
    await svc.signOut();
    if (!mounted) return;
    setState(() {
      _emailCtrl.text = email;
      _showResend = true;
      _error = 'Please verify your email first. Click the link we sent to $email '
          '(check spam), or enter your password and tap resend.';
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  String _friendlyAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':      return 'No account found with this email.';
      case 'wrong-password':      return 'Incorrect password. Please try again.';
      case 'invalid-email':       return 'The email address is not valid.';
      case 'user-disabled':       return 'This account has been disabled.';
      case 'too-many-requests':   return 'Too many attempts. Please wait and try again.';
      case 'network-request-failed': return 'Network error. Check your connection.';
      case 'invalid-credential':  return 'Incorrect email or password.';
      default:                    return 'Sign-in failed. Please check your credentials.';
    }
  }

  Future<void> _signIn() async {
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please enter your email and password.');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
      _successMessage = null;
      _showResend = false;
    });

    try {
      final svc = ref.read(firebaseServiceProvider);
      // 1. Authenticate credentials with Firebase Auth
      await svc.signInWithEmail(email, password);

      // 2. Check if email is activated/verified
      final isVerified = await svc.isCurrentEmailVerified();

      if (!isVerified) {
        // Block unactivated user and sign out immediately
        await svc.signOut();
        if (mounted) {
          setState(() {
            _showResend = true;
            _error = 'Account is not activated yet. Click the verification link in your email '
                '(check spam), or tap resend for a new one.';
          });
        }
        return;
      }

      // 3. Invalidate profile state and navigate to Dashboard upon verified sign-in
      ref.invalidate(profileServiceProvider);
      if (mounted) {
        context.go(AppRoutes.dashboard);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _friendlyAuthError(e));
    } catch (e) {
      if (mounted) setState(() => _error = 'An unexpected error occurred. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resendActivation() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) return;

    setState(() {
      _isResending = true;
      _error = null;
    });

    try {
      // The unverified user was signed out above, so there is no session:
      // confirm the typed credentials over REST and send the link.
      await ref.read(authEmailServiceProvider)
          .sendVerificationWithCredentials(email, _passwordCtrl.text);
      if (mounted) {
        setState(() {
          _successMessage = 'A fresh activation email has been sent to $email!';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not resend email: $e');
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Center(
        child: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Logo
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: GlassConstants.cyanGradient,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: GlassConstants.cardShadow,
                ),
                alignment: Alignment.center,
                child: const Text(
                  'Z',
                  style: TextStyle(
                    fontFamily: 'Rajdhani',
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF06070F),
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Text('WELCOME TO', style: theme.textTheme.labelSmall),
              const SizedBox(height: 4),
              Text(
                'Z.A.R.I.',
                style: theme.textTheme.displayMedium?.copyWith(
                  color: GlassConstants.neonCyan,
                  letterSpacing: 8,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Zero-latency Application Resource Intelligence',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 40),

              // Email
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.email_outlined, size: 18),
                ),
              ),
              const SizedBox(height: 16),

              // Password
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  prefixIcon: Icon(Icons.lock_outline_rounded, size: 18),
                ),
                onSubmitted: (_) => _signIn(),
              ),
              const SizedBox(height: 8),

              // Success Message
              if (_successMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: GlassConstants.greenFill,
                    borderRadius: GlassConstants.smallRadius,
                    border: Border.all(
                      color: GlassConstants.borderSuccess.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_outline_rounded,
                          size: 16, color: GlassConstants.neonGreen),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _successMessage!,
                          style: const TextStyle(
                            color: GlassConstants.neonGreen,
                            fontSize: 12,
                            fontFamily: 'JetBrainsMono',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Error Message
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: GlassConstants.redFill,
                    borderRadius: GlassConstants.smallRadius,
                    border: Border.all(
                      color: GlassConstants.borderDanger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.error_outline_rounded,
                              size: 16, color: GlassConstants.neonRed),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                color: GlassConstants.neonRed,
                                fontSize: 12,
                                fontFamily: 'JetBrainsMono',
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_showResend) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _isResending ? null : _resendActivation,
                            icon: _isResending
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: GlassConstants.neonCyan,
                                    ),
                                  )
                                : const Icon(Icons.forward_to_inbox_rounded, size: 14),
                            label: Text(
                              _isResending ? 'SENDING...' : 'RESEND ACTIVATION EMAIL',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // Sign in button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _signIn,
                  child: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Text('SIGN IN'),
                ),
              ),
              const SizedBox(height: 12),

              // Forgot password
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: _isLoading ? null : () => context.go(AppRoutes.forgotPassword),
                  child: const Text('Forgot Password?',
                    style: TextStyle(color: GlassConstants.neonCyan, fontSize: 13)),
                ),
              ),
              const SizedBox(height: 4),

              // Create account
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isLoading ? null : () => context.go(AppRoutes.createAccount),
                  icon: const Icon(Icons.person_add_rounded, size: 16),
                  label: const Text('CREATE AN ACCOUNT'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
