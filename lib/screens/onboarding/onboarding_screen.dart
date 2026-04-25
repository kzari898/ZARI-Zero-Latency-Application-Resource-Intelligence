// ============================================================
//  screens/onboarding/onboarding_screen.dart
//  Module 0 – Onboarding / Auth gate.
//  Shown when the user is not logged in.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../services/firebase_service.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _emailCtrl    = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final svc = ref.read(firebaseServiceProvider);
      await svc.signInWithEmail(_emailCtrl.text.trim(), _passwordCtrl.text);
      if (mounted) context.go(AppRoutes.dashboard);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFF06070F),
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
              const SizedBox(height: 48),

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

              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: GlassConstants.neonRed,
                    fontSize: 12,
                    fontFamily: 'JetBrainsMono',
                  ),
                ),
              ],
              const SizedBox(height: 24),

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
            ],
          ),
        ),
      ),
    );
  }
}
