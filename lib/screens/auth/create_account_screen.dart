// ============================================================
//  screens/auth/create_account_screen.dart
//  ZARI – Create Your ZARI Account  v3
//  Left: Visme Tradeshow Registration embed  |  Right: Flutter form
// ============================================================

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/firebase_service.dart';
import '../../widgets/glass_card.dart';

// ═══════════════════════════════════════════════════════════════
//  CreateAccountScreen
// ═══════════════════════════════════════════════════════════════
class CreateAccountScreen extends ConsumerStatefulWidget {
  const CreateAccountScreen({super.key});

  @override
  ConsumerState<CreateAccountScreen> createState() => _CreateAccountScreenState();
}

class _CreateAccountScreenState extends ConsumerState<CreateAccountScreen>
    with SingleTickerProviderStateMixin {
  final _formKey      = GlobalKey<FormState>();
  final _emailCtrl    = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl  = TextEditingController();

  bool _isLoading     = false;
  bool _obscurePw     = true;
  bool _obscureConfirm = true;
  bool _agree         = true;
  String? _error;

  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 600))
      ..forward();
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  String? _validateEmail(String? v) {
    final value = (v ?? '').trim();
    if (value.isEmpty) return 'Email is required';
    if (!value.endsWith('@gmail.com')) return 'Must be a @gmail.com address';
    if (value.split('@').first.length < 4) return 'Username must be ≥ 4 characters';
    return null;
  }

  String? _validatePassword(String? v) {
    final value = v ?? '';
    if (value.isEmpty) return 'Password is required';
    if (!RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)[a-zA-Z\d\w\W]{8,}$').hasMatch(value)) {
      return 'Min 8 chars · uppercase · lowercase · number';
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
    if (s == 2) return 'OK';
    if (s == 3) return 'STRONG';
    return 'ELITE';
  }

  String _friendlyAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':  return 'An account with this email already exists.';
      case 'invalid-email':         return 'The email address is not valid.';
      case 'operation-not-allowed': return 'Email/password accounts are not enabled.';
      case 'weak-password':         return 'Password is too weak. Use at least 8 characters.';
      case 'network-request-failed': return 'Network error. Check your connection.';
      case 'too-many-requests':     return 'Too many attempts. Please wait and try again.';
      default:                      return 'Could not create your account. Please try again.';
    }
  }

  Future<void> _create() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agree) {
      setState(() => _error = 'You must accept the terms to join ZARI.');
      return;
    }
    setState(() { _isLoading = true; _error = null; });
    try {
      final svc = ref.read(firebaseServiceProvider);
      await svc.registerWithEmail(_emailCtrl.text.trim(), _passwordCtrl.text);
      // Navigation is handled automatically by the GoRouter auth redirect guard.
      // After auth state changes, the guard will redirect to dashboard.
      // We then manually push to permissions from there if needed.
      if (mounted) context.go(AppRoutes.permissions);
    } on FirebaseAuthException catch (e) {
      setState(() => _error = _friendlyAuthError(e));
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme  = Theme.of(context);
    final pw     = _passwordCtrl.text;
    final score  = _strengthScore(pw);
    final sColor = _strengthColor(score);

    return Scaffold(
      backgroundColor: GlassConstants.scaffoldBg,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              GlassConstants.neonViolet.withValues(alpha: 0.08),
              GlassConstants.neonCyan.withValues(alpha: 0.04),
              GlassConstants.scaffoldBg,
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
                constraints: const BoxConstraints(maxWidth: 460),
                child: SingleChildScrollView(
                  child: GlassCard(
                    padding: const EdgeInsets.all(28),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header
                          Row(
                            children: [
                              Container(
                                width: 42, height: 42,
                                decoration: BoxDecoration(
                                  gradient: GlassConstants.cyanGradient,
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: GlassConstants.cardShadow,
                                ),
                                alignment: Alignment.center,
                                child: const Text('Z',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontFamily: 'JetBrainsMono',
                                    fontSize: 22, fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('JOIN ZARI',
                                      style: theme.textTheme.headlineSmall?.copyWith(
                                        letterSpacing: 2,
                                      )),
                                    Text('Create your ZARI account to get started',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: GlassConstants.textMuted,
                                      )),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Back',
                                onPressed: _isLoading ? null : () => context.pop(),
                                icon: const Icon(Icons.close_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 2,
                            decoration: BoxDecoration(
                              gradient: GlassConstants.cyanGradient,
                              borderRadius: GlassConstants.pillRadius,
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Email
                          TextFormField(
                            controller: _emailCtrl,
                            enabled: !_isLoading,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email, AutofillHints.username],
                            validator: _validateEmail,
                            decoration: const InputDecoration(
                              labelText: 'ZARI Account Email',
                              prefixIcon: Icon(Icons.alternate_email_rounded, size: 18),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Password
                          TextFormField(
                            controller: _passwordCtrl,
                            enabled: !_isLoading,
                            obscureText: _obscurePw,
                            autofillHints: const [AutofillHints.newPassword],
                            validator: _validatePassword,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Create Password',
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

                          // Strength bar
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
                              Text(_strengthLabel(score),
                                style: TextStyle(
                                  fontFamily: 'JetBrainsMono', fontSize: 10,
                                  letterSpacing: 2, color: sColor,
                                  fontWeight: FontWeight.w700,
                                )),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Confirm password
                          TextFormField(
                            controller: _confirmCtrl,
                            enabled: !_isLoading,
                            obscureText: _obscureConfirm,
                            autofillHints: const [AutofillHints.newPassword],
                            validator: _validateConfirm,
                            onFieldSubmitted: (_) => (!_isLoading) ? _create() : null,
                            decoration: InputDecoration(
                              labelText: 'Confirm Password',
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
                          const SizedBox(height: 12),

                          // Terms checkbox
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

                          // Error
                          if (_error != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: GlassConstants.redFill,
                                borderRadius: GlassConstants.smallRadius,
                                border: Border.all(color: GlassConstants.borderDanger.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline_rounded,
                                    size: 14, color: GlassConstants.neonRed),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(_error!,
                                      style: const TextStyle(
                                        color: GlassConstants.neonRed, fontSize: 12,
                                        fontFamily: 'JetBrainsMono',
                                      )),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 18),

                          // Create account button
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _isLoading ? null : _create,
                              icon: _isLoading
                                ? const SizedBox(
                                    width: 16, height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.person_add_rounded, size: 18),
                              label: Text(_isLoading ? 'CREATING YOUR ACCOUNT...' : 'CREATE MY ZARI ACCOUNT'),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _isLoading ? null : () => context.go(AppRoutes.signIn),
                              icon: const Icon(Icons.login_rounded, size: 18),
                              label: const Text('SIGN IN TO EXISTING ACCOUNT'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
