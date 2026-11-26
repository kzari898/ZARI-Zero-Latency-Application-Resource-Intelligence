// ============================================================
//  screens/auth/forgot_password_screen.dart
//  Z.A.R.I. password recovery via Firebase Auth reset link.
//
//  Works on the free Spark plan (no Cloud Functions):
//    1. User enters their email; Firebase emails a reset link.
//    2. The link opens Firebase's hosted page where the new password
//       is set; the user then signs in here with it.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/auth_email_service.dart';
import '../../core/motion/motion.dart';
import '../../widgets/auth_split_layout.dart';

enum ForgotPasswordStep { requestLink, linkSent }

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  ForgotPasswordStep _currentStep = ForgotPasswordStep.requestLink;

  final _emailCtrl = TextEditingController();
  bool _isLoading = false;
  String? _error;
  String? _info;

  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    setState(() => _cooldownSeconds = 60);
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_cooldownSeconds > 0) {
        if (mounted) setState(() => _cooldownSeconds--);
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _sendResetLink({bool resend = false}) async {
    final email = _emailCtrl.text.trim();
    if (!AuthEmailService.isValidEmail(email)) {
      setState(() => _error = 'Please enter a valid email address.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _info = null;
    });

    try {
      await ref.read(authEmailServiceProvider).sendPasswordResetEmail(email);
      if (mounted) {
        setState(() {
          _currentStep = ForgotPasswordStep.linkSent;
          _isLoading = false;
          if (resend) _info = 'A new reset link has been sent.';
        });
        _startCooldown();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AuthSplitLayout(
      headline: 'Locked out? It happens.',
      body: 'We will email you a secure link to choose a new password. '
          'Your settings, pinned apps and history stay exactly as they are.',
      topAction: AuthSwitchLink(
        question: 'Remembered it?',
        action: 'Sign in',
        onTap: () => context.go(AppRoutes.signIn),
      ),
      child: AnimatedSwitcher(
        duration: Motion.of(context, Motion.slide),
        child: KeyedSubtree(
          key: ValueKey(_currentStep),
          child: _currentStep == ForgotPasswordStep.requestLink
              ? _buildRequestStep(theme, isDark)
              : _buildLinkSentStep(theme, isDark),
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════════════
  //  STEP 1: Request reset link
  // ════════════════════════════════════════════════════════════
  Widget _buildRequestStep(ThemeData theme, bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _badge(Icons.lock_reset_rounded),
        const SizedBox(height: 20),
        _title(theme, 'Reset your password'),
        const SizedBox(height: 8),
        _muted(isDark,
            'Enter your registered email address. We will email you a secure link to set a new password.'),
        const SizedBox(height: 24),
        Reveal(child: _error == null ? null : Padding(key: ValueKey(_error), padding: const EdgeInsets.only(bottom: 16),
            child: _banner(_error!, GlassConstants.neonRed, Icons.error_outline_rounded))),
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _isLoading ? null : _sendResetLink(),
          style: const TextStyle(fontSize: 14),
          decoration: const InputDecoration(
            labelText: 'Registered email address',
            hintText: 'user@example.com',
            prefixIcon: Icon(Icons.email_outlined, size: 20),
          ),
        ),
        const SizedBox(height: 24),
        _primaryButton(theme, 'Send reset link', _isLoading ? null : () => _sendResetLink()),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: () => context.go(AppRoutes.signIn),
          icon: const Icon(Icons.arrow_back_rounded, size: 16),
          label: const Text('Back to sign in'),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  //  STEP 2: Link sent - instructions
  // ════════════════════════════════════════════════════════════
  Widget _buildLinkSentStep(ThemeData theme, bool isDark) {
    final mutedColor = theme.colorScheme.onSurfaceVariant;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _badge(Icons.mark_email_read_rounded),
        const SizedBox(height: 20),
        _title(theme, 'Check your email'),
        const SizedBox(height: 8),
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: TextStyle(color: mutedColor, fontSize: 13, height: 1.5),
            children: [
              const TextSpan(text: 'If an account exists for '),
              TextSpan(
                text: _emailCtrl.text.trim(),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                  ),
              ),
              const TextSpan(text: ', a password reset link is on its way.'),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_info != null) ...[_banner(_info!, GlassConstants.neonGreen, Icons.check_circle_outline_rounded), const SizedBox(height: 14)],
        Reveal(child: _error == null ? null : Padding(key: ValueKey(_error), padding: const EdgeInsets.only(bottom: 14),
            child: _banner(_error!, GlassConstants.neonRed, Icons.error_outline_rounded))),
        _step(isDark, '1', 'Open the email from Firebase (check your spam or junk folder).'),
        _step(isDark, '2', 'Click the reset link and choose a new password on the page that opens.'),
        _step(isDark, '3', 'Come back here and sign in with your new password.'),
        const SizedBox(height: 20),
        _primaryButton(theme, 'Back to sign in', () => context.go(AppRoutes.signIn)),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () => setState(() {
                _currentStep = ForgotPasswordStep.requestLink;
                _error = null;
                _info = null;
              }),
              child: const Text('Change email'),
            ),
            TextButton(
              onPressed: (_cooldownSeconds > 0 || _isLoading) ? null : () => _sendResetLink(resend: true),
              child: Text(_cooldownSeconds > 0 ? 'Resend in ${_cooldownSeconds}s' : 'Resend link'),
            ),
          ],
        ),
      ],
    );
  }

  // ── Small building blocks ────────────────────────────────────

  Widget _badge(IconData icon) => Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: GlassConstants.neonViolet.withValues(alpha: 0.12),
          borderRadius: GlassConstants.largeRadius,
        ),
        child: Icon(icon, color: GlassConstants.neonViolet, size: 28),
      );

  Widget _title(ThemeData theme, String text) => Text(text, style: theme.textTheme.headlineSmall);

  Widget _muted(bool isDark, String text) => Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      );

  Widget _step(bool isDark, String n, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: GlassConstants.neonCyan, width: 1.2),
              ),
              child: Text(n, style: const TextStyle(fontSize: 11, color: GlassConstants.neonCyan, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: Theme.of(context).colorScheme.onSurface,
                  )),
            ),
          ],
        ),
      );

  Widget _primaryButton(ThemeData theme, String label, VoidCallback? onPressed) => SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton(
          onPressed: onPressed,
          child: AnimatedSwitcher(duration: Motion.of(context, Motion.panel), child: _isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: theme.colorScheme.onPrimary),
                )
              : Text(label)),
        ),
      );

  Widget _banner(String text, Color color, IconData icon) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: GlassConstants.smallRadius,
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 12))),
          ],
        ),
      );
}
