// ============================================================
//  screens/auth/forgot_password_screen.dart
//  Z.A.R.I. Instant OTP -> In-App Master Reset & Web Gate Option
// ============================================================

import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/email_otp_service.dart';
import '../../widgets/glass_card.dart';

enum ForgotPasswordStep {
  requestOtp,
  enterOtp,
  setNewPassword,
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  ForgotPasswordStep _currentStep = ForgotPasswordStep.requestOtp;

  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  String? _error;
  String? _successMessage;
  String? _resetToken;

  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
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

  /// Step 1: Send OTP & Firebase Reset Email
  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Please enter a valid email address.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _successMessage = null;
    });

    try {
      final otpService = ref.read(emailOtpServiceProvider);
      await otpService.sendPasswordResetOtp(email);

      if (mounted) {
        setState(() {
          _currentStep = ForgotPasswordStep.enterOtp;
          _isLoading = false;
        });
        _startCooldown();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  /// Step 2: Verify OTP & Prepare Reset Handshake
  Future<void> _verifyOtp() async {
    final email = _emailCtrl.text.trim();
    final otp = _otpCtrl.text.trim();

    if (otp.length != 6) {
      setState(() => _error = 'Please enter the complete 6-digit verification code.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final otpService = ref.read(emailOtpServiceProvider);
      final result = await otpService.verifyOtpAndGetResetToken(
        email: email,
        otp: otp,
      );

      if (mounted) {
        setState(() {
          _resetToken = result.token;
          _currentStep = ForgotPasswordStep.setNewPassword;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  /// Step 3: Complete Password Reset in Firebase Auth & Auto Sign In
  Future<void> _completeResetInApp() async {
    final email = _emailCtrl.text.trim();
    final newPassword = _newPasswordCtrl.text;
    final confirmPassword = _confirmPasswordCtrl.text;

    if (newPassword.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    if (newPassword != confirmPassword) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final otpService = ref.read(emailOtpServiceProvider);
      final token = _resetToken;
      if (token == null) {
        throw Exception('Reset session expired. Please request a new code.');
      }
      await otpService.completePasswordReset(
        email: email,
        token: token,
        newPassword: newPassword,
      );

      // Successfully updated on Google servers! Attempt instant sign in
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: newPassword,
        );
        if (mounted) {
          context.go(AppRoutes.dashboard);
          return;
        }
      } catch (signInErr) {
        debugPrint('Auto sign-in notice: $signInErr');
      }

      if (mounted) {
        setState(() {
          _isLoading = false;
          _successMessage = 'Password updated successfully! You can now sign in.';
        });
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) context.go(AppRoutes.signIn);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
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
                ? [
                    const Color(0xFF04060A),
                    const Color(0xFF080C14),
                    const Color(0xFF0D121F),
                  ]
                : [
                    const Color(0xFFE2E8F0),
                    const Color(0xFFCBD5E1),
                    const Color(0xFFF1F5F9),
                  ],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: GlassCard(
                padding: const EdgeInsets.all(32),
                child: _buildCurrentStepView(theme, isDark),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStepView(ThemeData theme, bool isDark) {
    switch (_currentStep) {
      case ForgotPasswordStep.requestOtp:
        return _buildRequestStep(theme, isDark);
      case ForgotPasswordStep.enterOtp:
        return _buildOtpStep(theme, isDark);
      case ForgotPasswordStep.setNewPassword:
        return _buildSetNewPasswordStep(theme, isDark);
    }
  }

  // ════════════════════════════════════════════════════════════
  //  STEP 1: Request 6-Digit Verification Code
  // ════════════════════════════════════════════════════════════
  Widget _buildRequestStep(ThemeData theme, bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Brand Header
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: GlassConstants.cyanGradient,
            boxShadow: [
              BoxShadow(
                color: GlassConstants.neonCyan.withValues(alpha: 0.3),
                blurRadius: 16,
              ),
            ],
          ),
          child: const Icon(
            Icons.lock_reset_rounded,
            color: Color(0xFF06070F),
            size: 28,
          ),
        ),
        const SizedBox(height: 20),

        Text(
          'RECOVER ACCESS',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
            fontFamily: 'Rajdhani',
          ),
        ),
        const SizedBox(height: 8),

        Text(
          'Enter your registered email address to receive a secure 6-digit verification code.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isDark ? const Color(0xFF94A3B8) : GlassConstants.textMuted,
            fontSize: 13,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 24),

        if (_error != null) ...[
          _buildErrorBanner(),
          const SizedBox(height: 16),
        ],

        // Email Input
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _sendOtp(),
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

        // Submit Button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _sendOtp,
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
                : const Text(
                    'SEND VERIFICATION CODE',
                    style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.5),
                  ),
          ),
        ),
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
  //  STEP 2: Enter 6-Digit OTP
  // ════════════════════════════════════════════════════════════
  Widget _buildOtpStep(ThemeData theme, bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [GlassConstants.neonCyan, GlassConstants.neonViolet],
            ),
            boxShadow: [
              BoxShadow(
                color: GlassConstants.neonCyan.withValues(alpha: 0.3),
                blurRadius: 16,
              ),
            ],
          ),
          child: const Icon(
            Icons.mark_email_read_rounded,
            color: Color(0xFF06070F),
            size: 28,
          ),
        ),
        const SizedBox(height: 20),

        Text(
          'ENTER VERIFICATION CODE',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
            fontFamily: 'Rajdhani',
          ),
        ),
        const SizedBox(height: 8),

        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: TextStyle(
              color: isDark ? const Color(0xFF94A3B8) : GlassConstants.textMuted,
              fontSize: 13,
              height: 1.5,
            ),
            children: [
              const TextSpan(text: 'We sent a 6-digit code to '),
              TextSpan(
                text: _emailCtrl.text.trim(),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: GlassConstants.neonCyan,
                  fontFamily: 'JetBrainsMono',
                ),
              ),
              const TextSpan(text: '.\nCheck your inbox or spam folder.'),
            ],
          ),
        ),
        const SizedBox(height: 24),

        if (_error != null) ...[
          _buildErrorBanner(),
          const SizedBox(height: 16),
        ],

        // 6-digit OTP Input
        TextField(
          controller: _otpCtrl,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 28,
            fontWeight: FontWeight.bold,
            letterSpacing: 10,
            color: GlassConstants.neonCyan,
          ),
          decoration: InputDecoration(
            counterText: '',
            hintText: '000000',
            hintStyle: TextStyle(
              color: isDark ? Colors.white24 : Colors.black26,
              letterSpacing: 10,
            ),
            filled: true,
            fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: GlassConstants.neonCyan, width: 2),
            ),
          ),
          onChanged: (val) {
            if (val.trim().length == 6) {
              _verifyOtp();
            }
          },
        ),
        const SizedBox(height: 20),

        // Verify Button
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _verifyOtp,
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
                : const Text(
                    'VERIFY CODE',
                    style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.5),
                  ),
          ),
        ),
        const SizedBox(height: 16),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () {
                setState(() {
                  _currentStep = ForgotPasswordStep.requestOtp;
                  _otpCtrl.clear();
                  _error = null;
                });
              },
              child: const Text('Change Email'),
            ),
            TextButton(
              onPressed: _cooldownSeconds > 0 ? null : _sendOtp,
              child: Text(
                _cooldownSeconds > 0 ? 'Resend in ${_cooldownSeconds}s' : 'Resend Code',
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ════════════════════════════════════════════════════════════
  //  STEP 3: Set New Master Password (In-App + Web Gate)
  // ════════════════════════════════════════════════════════════
  Widget _buildSetNewPasswordStep(ThemeData theme, bool isDark) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Security Verified Badge
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF00FF88).withValues(alpha: 0.12),
            border: Border.all(color: const Color(0xFF00FF88), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF00FF88).withValues(alpha: 0.25),
                blurRadius: 18,
              ),
            ],
          ),
          child: const Icon(
            Icons.verified_user_rounded,
            color: Color(0xFF00FF88),
            size: 30,
          ),
        ),
        const SizedBox(height: 16),

        Text(
          'SET NEW MASTER PASSWORD',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
            fontFamily: 'Rajdhani',
            color: const Color(0xFF00FF88),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _emailCtrl.text.trim(),
          style: const TextStyle(
            fontFamily: 'JetBrainsMono',
            color: GlassConstants.neonCyan,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 16),

        if (_error != null) ...[
          _buildErrorBanner(),
          const SizedBox(height: 14),
        ],

        if (_successMessage != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF00FF88).withValues(alpha: 0.1),
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: const Color(0xFF00FF88).withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF00FF88), size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _successMessage!,
                    style: const TextStyle(
                      color: Color(0xFF00FF88),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // New Password Field
        TextField(
          controller: _newPasswordCtrl,
          obscureText: _obscureNewPassword,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            labelText: 'New Master Password',
            hintText: 'At least 6 characters',
            prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
            suffixIcon: IconButton(
              icon: Icon(_obscureNewPassword ? Icons.visibility_off : Icons.visibility, size: 18),
              onPressed: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
            ),
            filled: true,
            fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: GlassConstants.neonCyan, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Confirm Password Field
        TextField(
          controller: _confirmPasswordCtrl,
          obscureText: _obscureConfirmPassword,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            labelText: 'Confirm Master Password',
            hintText: 'Re-enter your new password',
            prefixIcon: const Icon(Icons.lock_reset_rounded, size: 20),
            suffixIcon: IconButton(
              icon: Icon(_obscureConfirmPassword ? Icons.visibility_off : Icons.visibility, size: 18),
              onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
            ),
            filled: true,
            fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: GlassConstants.neonCyan, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // PRIMARY BUTTON: Update Master Password & Auto Sign In
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _completeResetInApp,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00FF88),
              foregroundColor: const Color(0xFF06070F),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              shadowColor: const Color(0xFF00FF88).withValues(alpha: 0.4),
              elevation: 4,
            ),
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF06070F)),
                  )
                : const Text(
                    'UPDATE PASSWORD & SIGN IN',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      fontSize: 13,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () => context.go(AppRoutes.signIn),
          child: const Text('Back to Sign In'),
        ),
      ],
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: GlassConstants.neonRed.withValues(alpha: 0.1),
        borderRadius: GlassConstants.smallRadius,
        border: Border.all(color: GlassConstants.neonRed.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: GlassConstants.neonRed, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(
                color: GlassConstants.neonRed,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
