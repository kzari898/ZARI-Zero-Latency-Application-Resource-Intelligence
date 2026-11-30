// ============================================================
//  screens/onboarding/onboarding_screen.dart
//  Module 0 – Sign in.
//  Shown when the user is not logged in (split brand panel + form).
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
import '../../core/motion/motion.dart';
import '../../widgets/auth_split_layout.dart';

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

  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AuthSplitLayout(
      panelOnRight: true,
      headline: 'Pick up where you left off.',
      body: 'Sign in and ZARI goes back to work: learning your routine and '
          'loading the next app into memory before you reach for it.',
      topAction: AuthSwitchLink(
        question: 'New to ZARI?',
        action: 'Create an account',
        onTap: _isLoading ? null : () => context.go(AppRoutes.createAccount),
      ),
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthHeader(
              title: 'Welcome back',
              subtitle: 'Sign in with the email you registered with.',
            ),

            const AuthFieldLabel('Email'),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email, AutofillHints.username],
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                hintText: 'you@example.com',
                prefixIcon: Icon(Icons.email_outlined, size: 18),
              ),
            ),
            const SizedBox(height: 20),

            AuthFieldLabel(
              'Password',
              trailing: GestureDetector(
                onTap: _isLoading ? null : () => context.go(AppRoutes.forgotPassword),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Text('Forgot password?', style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary, fontWeight: FontWeight.w600,
                  )),
                ),
              ),
            ),
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscure,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                hintText: 'Your password',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18),
                  tooltip: _obscure ? 'Show password' : 'Hide password',
                ),
              ),
              onSubmitted: (_) => _signIn(),
            ),

            // Success message
            if (_successMessage != null) ...[
              const SizedBox(height: 16),
              _Notice(text: _successMessage!, color: GlassConstants.neonGreen, icon: Icons.check_circle_outline_rounded),
            ],

            // The error opens with a short slide instead of popping in.
            Reveal(child: _error == null ? null : Padding(
              key: ValueKey(_error),
              padding: const EdgeInsets.only(top: 16),
              child: _Notice(
                text: _error!,
                color: GlassConstants.neonRed,
                icon: Icons.error_outline_rounded,
                action: !_showResend ? null : OutlinedButton.icon(
                  onPressed: _isResending ? null : _resendActivation,
                  icon: _isResending
                      ? const SizedBox(width: 14, height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.forward_to_inbox_rounded, size: 16),
                  label: Text(_isResending ? 'Sending…' : 'Resend activation email'),
                ),
              ),
            )),
            const SizedBox(height: 28),

            ElevatedButton(
              onPressed: _isLoading ? null : _signIn,
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 50)),
              child: AnimatedSwitcher(duration: Motion.of(context, Motion.panel), child: _isLoading
                  ? SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: theme.colorScheme.onPrimary),
                    )
                  : const Text('Sign in')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tinted notice (error or success) with an optional action under the text.
class _Notice extends StatelessWidget {
  final String text;
  final Color color;
  final IconData icon;
  final Widget? action;
  const _Notice({required this.text, required this.color, required this.icon, this.action});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(fontSize: 13, height: 1.4, color: color))),
          ]),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}
