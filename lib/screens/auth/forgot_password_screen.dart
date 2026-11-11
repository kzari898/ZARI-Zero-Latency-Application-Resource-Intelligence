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
import '../../widgets/glass_card.dart';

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

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? const [Color(0xFF04060A), Color(0xFF080C14), Color(0xFF0D121F)]
                : const [Color(0xFFE2E8F0), Color(0xFFCBD5E1), Color(0xFFF1F5F9)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: GlassCard(
                padding: const EdgeInsets.all(32),
                child: _currentStep == ForgotPasswordStep.requestLink
                    ? _buildRequestStep(theme, isDark)
                    : _buildLinkSentStep(theme, isDark),
              ),
            ),
          ),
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
        _badge(Icons.lock_reset_rounded, GlassConstants.cyanGradient),
        const SizedBox(height: 20),
        _title(theme, 'RECOVER ACCESS'),
        const SizedBox(height: 8),
        _muted(isDark,
            'Enter your registered email address. We will email you a secure link to set a new password.'),
        const SizedBox(height: 24),
        if (_error != null) ...[_banner(_error!, GlassConstants.neonRed, Icons.error_outline_rounded), const SizedBox(height: 16)],
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _isLoading ? null : _sendResetLink(),
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            labelText: 'Registered Email Address',
            hintText: 'user@example.com',
            prefixIcon: const Icon(Icons.email_outlined, size: 20),
            filled: true,
            fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: GlassConstants.neonCyan, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 24),
        _primaryButton('SEND RESET LINK', _isLoading ? null : () => _sendResetLink()),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: () => context.go(AppRoutes.signIn),
          icon: const Icon(Icons.arrow_back_rounded, size: 16),
          label: const Text('Back to Sign In'),
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  //  STEP 2: Link sent - instructions
  // ════════════════════════════════════════════════════════════
  Widget _buildLinkSentStep(ThemeData theme, bool isDark) {
    final mutedColor = isDark ? const Color(0xFF94A3B8) : GlassConstants.textMuted;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _badge(Icons.mark_email_read_rounded,
            const LinearGradient(colors: [GlassConstants.neonCyan, GlassConstants.neonViolet])),
        const SizedBox(height: 20),
        _title(theme, 'CHECK YOUR EMAIL'),
        const SizedBox(height: 8),
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: TextStyle(color: mutedColor, fontSize: 13, height: 1.5),
            children: [
              const TextSpan(text: 'If an account exists for '),
              TextSpan(
                text: _emailCtrl.text.trim(),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: GlassConstants.neonCyan,
                  fontFamily: 'JetBrainsMono',
                ),
              ),
              const TextSpan(text: ', a password reset link is on its way.'),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (_info != null) ...[_banner(_info!, GlassConstants.neonGreen, Icons.check_circle_outline_rounded), const SizedBox(height: 14)],
        if (_error != null) ...[_banner(_error!, GlassConstants.neonRed, Icons.error_outline_rounded), const SizedBox(height: 14)],
        _step(isDark, '1', 'Open the email from Firebase (check your spam or junk folder).'),
        _step(isDark, '2', 'Click the reset link and choose a new password on the page that opens.'),
        _step(isDark, '3', 'Come back here and sign in with your new password.'),
        const SizedBox(height: 20),
        _primaryButton('BACK TO SIGN IN', () => context.go(AppRoutes.signIn)),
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
              child: const Text('Change Email'),
            ),
            TextButton(
              onPressed: (_cooldownSeconds > 0 || _isLoading) ? null : () => _sendResetLink(resend: true),
              child: Text(_cooldownSeconds > 0 ? 'Resend in ${_cooldownSeconds}s' : 'Resend Link'),
            ),
          ],
        ),
      ],
    );
  }

  // ── Small building blocks ────────────────────────────────────

  Widget _badge(IconData icon, Gradient gradient) => Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: gradient,
          boxShadow: [BoxShadow(color: GlassConstants.neonCyan.withValues(alpha: 0.3), blurRadius: 16)],
        ),
        child: Icon(icon, color: const Color(0xFF06070F), size: 28),
      );

  Widget _title(ThemeData theme, String text) => Text(
        text,
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.bold,
          letterSpacing: 2,
          fontFamily: 'Rajdhani',
        ),
      );

  Widget _muted(bool isDark, String text) => Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: isDark ? const Color(0xFF94A3B8) : GlassConstants.textMuted,
          fontSize: 13,
          height: 1.5,
        ),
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
                    color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                  )),
            ),
          ],
        ),
      );

  Widget _primaryButton(String label, VoidCallback? onPressed) => SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: GlassConstants.neonCyan,
            foregroundColor: const Color(0xFF06070F),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF06070F)),
                )
              : Text(label, style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.5)),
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
