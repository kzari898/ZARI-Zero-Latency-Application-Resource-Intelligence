// ============================================================
//  screens/auth/create_account_screen.dart
//  ZARI – Create Account & Email Activation Verification
//  Flow:
//    1. Enter Email, Password, & Confirm Password -> Tap "CREATE ACCOUNT"
//    2. Shows "ACTIVATE YOUR EMAIL" Screen with live verification & resend
//    3. Once activated -> Transitions to Profile Setup (Name, Nickname, Picture, Age, Permissions, Welcome -> Dashboard)
// ============================================================

import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/email_address_validator.dart';
import '../../services/firebase_service.dart';
import '../../services/profile_service.dart';
import '../../widgets/glass_card.dart';

class CreateAccountScreen extends ConsumerStatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  ConsumerState<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends ConsumerState<CreateAccountScreen>
    with SingleTickerProviderStateMixin {
  final _formKey        = GlobalKey<FormState>();
  final _emailCtrl      = TextEditingController();
  final _passwordCtrl   = TextEditingController();
  final _confirmCtrl    = TextEditingController();

  int _step             = 0; // 0: Credentials, 1: Email Activation
  bool _isLoading       = false;
  bool _isChecking      = false;
  bool _isResending     = false;
  bool _obscurePw       = true;
  bool _obscureConfirm  = true;
  bool _agree           = true;
  String? _error;
  String? _successMsg;

  // Resend cooldown timer
  int _resendCooldown = 0;
  Timer? _cooldownTimer;

  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..forward();
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  String? _validateEmail(String? v) {
    final value = (v ?? '').trim();
    if (value.isEmpty) return 'Email is required';
    // Offline rules (format, disposable). Typos are offered as a fix below,
    // and the domain's mail servers are checked when the form is submitted.
    final r = ref.read(emailAddressValidatorProvider).checkSyntax(value);
    if (r.status == EmailCheckStatus.invalidFormat || r.status == EmailCheckStatus.disposable) {
      return r.message;
    }
    return null;
  }

  /// "Did you mean ...@gmail.com?" offered when a typo is detected.
  String? _emailSuggestion;

  String? _validatePassword(String? v) {
    final value = v ?? '';
    if (value.isEmpty) return 'Password is required';
    if (value.length < 8) return 'Password must be at least 8 characters';
    if (!RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)[a-zA-Z\d\w\W]{8,}$').hasMatch(value)) {
      return 'Include uppercase, lowercase, and a number';
    }
    return null;
  }

  String? _validateConfirm(String? v) {
    if ((v ?? '').isEmpty) return 'Confirm your password';
    if (v != _passwordCtrl.text) return 'Passwords do not match';
    return null;
  }

  int _strengthScore(String v) {
    int s = 0;
    if (v.length >= 8) s++;
    if (RegExp(r'[A-Z]').hasMatch(v)) s++;
    if (RegExp(r'[0-9]').hasMatch(v)) s++;
    if (RegExp(r'[!@#\$%^&*(),.?":{}|<>_\-+=/\\\[\]]').hasMatch(v)) s++;
    return s;
  }

  Color _strengthColor(int s) {
    if (s <= 1) return GlassConstants.neonRed;
    if (s == 2) return GlassConstants.neonAmber;
    if (s == 3) return GlassConstants.neonCyan;
    return GlassConstants.neonGreen;
  }

  String _strengthLabel(int s) {
    if (s <= 1) return 'WEAK';
    if (s == 2) return 'FAIR';
    if (s == 3) return 'STRONG';
    return 'EXCELLENT';
  }

  String _friendlyAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'invalid-email':
        return 'The email address is not formatted correctly.';
      case 'operation-not-allowed':
        return 'Email/password registration is disabled.';
      case 'weak-password':
        return 'Password is too weak. Please choose a stronger one.';
      case 'network-request-failed':
        return 'Network connection error. Please check your internet.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again in a few moments.';
      default:
        return e.message ?? 'Registration failed. Please try again.';
    }
  }

  // ── Step 0: Submit Credentials & Register ────────────────────
  Future<void> _createAccountAndRequestActivation() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agree) {
      setState(() => _error = 'You must accept the terms to proceed.');
      return;
    }

    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;

    setState(() {
      _isLoading = true;
      _error = null;
      _successMsg = null;
    });

    try {
      // 0. Make sure the address can be real before creating anything:
      //    typo -> offer the fix; disposable / domain without mail servers -> refuse.
      final check = await ref.read(emailAddressValidatorProvider).check(email);
      if (!check.isOk) {
        if (mounted) {
          setState(() {
            _error = check.message;
            _emailSuggestion = check.suggestion;
          });
        }
        return;
      }
      _emailSuggestion = null;

      final svc = ref.read(firebaseServiceProvider);
      // 1. Create account in Firebase
      await svc.registerWithEmail(email, password);

      // 2. Dispatch activation email (Firebase Auth mailer, no Cloud Functions)
      String? sendError;
      try {
        await svc.sendActivationEmail();
      } catch (e) {
        sendError = '$e';
        debugPrint('[CreateAccount] Activation email failed: $e');
      }

      // 3. Switch to Step 1 (Email Activation Screen)
      if (mounted) {
        setState(() {
          _step = 1;
          _resendCooldown = sendError == null ? 60 : 0;
          if (sendError != null) {
            _error = 'Account created, but the activation email could not be sent: $sendError '
                'Tap resend to try again.';
          }
        });
        if (sendError == null) _startCooldownTimer();
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _friendlyAuthError(e));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _startCooldownTimer() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown--);
      }
    });
  }

  // ── Step 1: Check Email Activation & Proceed ─────────────────
  Future<void> _checkActivationAndProceed() async {
    setState(() {
      _isChecking = true;
      _error = null;
      _successMsg = null;
    });

    try {
      final svc = ref.read(firebaseServiceProvider);
      final isVerified = await svc.isCurrentEmailVerified();

      if (isVerified) {
        ref.invalidate(profileServiceProvider);
        if (mounted) {
          context.go(AppRoutes.profileSetup);
        }
      } else {
        if (mounted) {
          setState(() {
            _error = 'Email not yet activated. Open the email from Firebase (check spam too), '
                'click the verification link, then tap this button.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not verify status: $e');
      }
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  // ── Step 1: Resend Activation Email ──────────────────────────
  Future<void> _resendActivationEmail() async {
    if (_resendCooldown > 0) return;
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) return;

    setState(() {
      _isResending = true;
      _error = null;
      _successMsg = null;
    });

    try {
      final svc = ref.read(firebaseServiceProvider);
      await svc.sendActivationEmail();
      if (mounted) {
        setState(() {
          _successMsg = 'A fresh activation link has been sent to $email';
          _resendCooldown = 60;
        });
        _startCooldownTimer();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Failed to resend activation email: $e');
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pw     = _passwordCtrl.text;
    final score  = _strengthScore(pw);
    final sColor = _strengthColor(score);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              GlassConstants.neonViolet.withValues(alpha: 0.08),
              GlassConstants.neonCyan.withValues(alpha: 0.04),
              theme.scaffoldBackgroundColor,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SingleChildScrollView(
                  child: GlassCard(
                    padding: const EdgeInsets.all(32),
                    child: _step == 0
                        ? _buildCredentialsForm(theme, isDark, score, sColor)
                        : _buildActivationScreen(theme, isDark),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Step 0 Form Widget ─────────────────────────────────────────
  Widget _buildCredentialsForm(
      ThemeData theme, bool isDark, int score, Color sColor) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: GlassConstants.cyanGradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: GlassConstants.cardShadow,
                ),
                alignment: Alignment.center,
                child: const Text(
                  'Z',
                  style: TextStyle(
                    color: Colors.white,
                    fontFamily: 'JetBrainsMono',
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CREATE ACCOUNT',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        letterSpacing: 2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Set your login credentials',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? const Color(0xFF6B6F9A) : GlassConstants.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Back to Welcome',
                onPressed: _isLoading ? null : () => context.go(AppRoutes.welcome),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            height: 2,
            decoration: BoxDecoration(
              gradient: GlassConstants.cyanGradient,
              borderRadius: GlassConstants.pillRadius,
            ),
          ),
          const SizedBox(height: 24),

          // Email Field
          TextFormField(
            controller: _emailCtrl,
            enabled: !_isLoading,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email, AutofillHints.username],
            validator: _validateEmail,
            decoration: const InputDecoration(
              labelText: 'Email Address *',
              hintText: 'you@example.com',
              prefixIcon: Icon(Icons.email_outlined, size: 18),
            ),
          ),
          const SizedBox(height: 16),

          // Password Field
          TextFormField(
            controller: _passwordCtrl,
            enabled: !_isLoading,
            obscureText: _obscurePw,
            autofillHints: const [AutofillHints.newPassword],
            validator: _validatePassword,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Password *',
              hintText: 'Min 8 characters',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
              suffixIcon: IconButton(
                onPressed: _isLoading ? null : () => setState(() => _obscurePw = !_obscurePw),
                icon: Icon(
                  _obscurePw ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                  size: 18,
                ),
                tooltip: _obscurePw ? 'Reveal password' : 'Hide password',
              ),
            ),
          ),

          // Strength meter
          if (_passwordCtrl.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: GlassConstants.pillRadius,
                    child: LinearProgressIndicator(
                      value: (score / 4).clamp(0.0, 1.0),
                      minHeight: 5,
                      backgroundColor: GlassConstants.borderWeak,
                      valueColor: AlwaysStoppedAnimation<Color>(sColor),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  _strengthLabel(score),
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    letterSpacing: 1.5,
                    color: sColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),

          // Confirm Password Field
          TextFormField(
            controller: _confirmCtrl,
            enabled: !_isLoading,
            obscureText: _obscureConfirm,
            autofillHints: const [AutofillHints.newPassword],
            validator: _validateConfirm,
            onFieldSubmitted: (_) => (!_isLoading) ? _createAccountAndRequestActivation() : null,
            decoration: InputDecoration(
              labelText: 'Confirm Password *',
              hintText: 'Re-enter password',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
              suffixIcon: IconButton(
                onPressed: _isLoading ? null : () => setState(() => _obscureConfirm = !_obscureConfirm),
                icon: Icon(
                  _obscureConfirm ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                  size: 18,
                ),
                tooltip: _obscureConfirm ? 'Reveal password' : 'Hide password',
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Terms agreement
          Row(
            children: [
              Checkbox(
                value: _agree,
                onChanged: _isLoading ? null : (v) => setState(() => _agree = v ?? false),
                side: const BorderSide(color: GlassConstants.borderMedium),
                activeColor: GlassConstants.neonCyan,
              ),
              Expanded(
                child: Text(
                  'I accept the ZARI Terms & Privacy Policy.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),

          // Error alert
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: GlassConstants.neonRed.withValues(alpha: 0.1),
                borderRadius: GlassConstants.smallRadius,
                border: Border.all(color: GlassConstants.neonRed.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, size: 16, color: GlassConstants.neonRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(fontSize: 12, color: GlassConstants.neonRed),
                    ),
                  ),
                  if (_emailSuggestion != null)
                    TextButton(
                      onPressed: () => setState(() {
                        _emailCtrl.text = _emailSuggestion!;
                        _emailSuggestion = null;
                        _error = null;
                      }),
                      child: const Text('Use it'),
                    ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 22),

          // Submit button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _createAccountAndRequestActivation,
              style: ElevatedButton.styleFrom(
                backgroundColor: GlassConstants.neonViolet,
                foregroundColor: Colors.white,
              ),
              icon: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text(
                _isLoading ? 'CREATING ACCOUNT...' : 'NEXT →',
                style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Already have account
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Already have an account? ', style: theme.textTheme.bodyMedium),
                TextButton(
                  onPressed: _isLoading ? null : () => context.go(AppRoutes.signIn),
                  child: const Text('Sign In'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Step 1 Activation Screen Widget ────────────────────────────
  Widget _buildActivationScreen(ThemeData theme, bool isDark) {
    final email = _emailCtrl.text.trim();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Glowing Icon
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            gradient: GlassConstants.cyanGradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: GlassConstants.accentShadow,
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.mark_email_read_rounded,
            size: 34,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 20),

        // Title & Subtitle
        Text(
          'ACTIVATE YOUR EMAIL',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 2,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'We have sent a verification email with an activation button to:',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isDark ? const Color(0xFF8B8FA8) : GlassConstants.textMuted,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),

        // Email address box
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: GlassConstants.neonCyan.withValues(alpha: 0.1),
            borderRadius: GlassConstants.smallRadius,
            border: Border.all(color: GlassConstants.neonCyan.withValues(alpha: 0.3)),
          ),
          child: Text(
            email,
            style: const TextStyle(
              fontFamily: 'JetBrainsMono',
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: GlassConstants.neonCyan,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Instructions note
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF16192E) : Colors.black.withValues(alpha: 0.03),
            borderRadius: GlassConstants.smallRadius,
            border: Border.all(color: GlassConstants.borderWeak),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: GlassConstants.neonCyan),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Click the verification link in the email we sent (check your spam folder too), then tap below to continue to your profile setup.',
                  style: TextStyle(fontSize: 11, color: GlassConstants.textMuted, height: 1.3),
                ),
              ),
            ],
          ),
        ),

        // Success Alert
        if (_successMsg != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: GlassConstants.greenFill,
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: GlassConstants.borderSuccess),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle_rounded, size: 16, color: GlassConstants.neonGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _successMsg!,
                    style: const TextStyle(fontSize: 12, color: GlassConstants.neonGreen),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Error Alert
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: GlassConstants.neonRed.withValues(alpha: 0.1),
              borderRadius: GlassConstants.smallRadius,
              border: Border.all(color: GlassConstants.neonRed.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded, size: 16, color: GlassConstants.neonRed),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(fontSize: 12, color: GlassConstants.neonRed),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 22),

        // Primary Action: I've activated my email
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _isChecking ? null : _checkActivationAndProceed,
            style: ElevatedButton.styleFrom(
              backgroundColor: GlassConstants.neonCyan,
              foregroundColor: const Color(0xFF06070F),
            ),
            icon: _isChecking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF06070F)),
                  )
                : const Icon(Icons.verified_user_rounded, size: 18),
            label: Text(
              _isChecking ? 'VERIFYING ACTIVATION...' : "I'VE ACTIVATED MY EMAIL →",
              style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1),
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Secondary Action: Resend email
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: (_isResending || _resendCooldown > 0) ? null : _resendActivationEmail,
            icon: _isResending
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: GlassConstants.neonCyan),
                  )
                : const Icon(Icons.forward_to_inbox_rounded, size: 16),
            label: Text(
              _isResending
                  ? 'SENDING...'
                  : (_resendCooldown > 0
                      ? 'RESEND EMAIL IN ${_resendCooldown}s'
                      : 'RESEND ACTIVATION EMAIL'),
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Back / Change Email
        TextButton.icon(
          onPressed: () => setState(() {
            _step = 0;
            _error = null;
            _successMsg = null;
          }),
          icon: const Icon(Icons.edit_outlined, size: 14),
          label: const Text('Change Email or Password', style: TextStyle(fontSize: 12)),
        ),
      ],
    );
  }
}
