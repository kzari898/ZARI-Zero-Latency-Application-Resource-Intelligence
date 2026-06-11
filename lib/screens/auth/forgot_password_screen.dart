import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'dart:convert';

import '../../core/constants/glass_constants.dart';
import '../../core/router/app_router.dart';
import '../../widgets/glass_card.dart';

enum ForgotPasswordState {
  email,
  otp,
  success
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _identifierCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  ForgotPasswordState _currentState = ForgotPasswordState.email;
  bool _isLoading = false;
  String? _error;
  bool _obscurePw = true;
  bool _obscureConfirm = true;

  // Timer state for OTP expiration and resend
  Timer? _cooldownTimer;
  int _cooldownSeconds = 0;

  @override
  void dispose() {
    _identifierCtrl.dispose();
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
        setState(() => _cooldownSeconds--);
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _sendOtp() async {
    final identifier = _identifierCtrl.text.trim();
    if (identifier.isEmpty) {
      setState(() => _error = 'Please enter a valid email or phone number.');
      return;
    }
    
    final isEmail = identifier.contains('@');
    if (isEmail) {
      if (!identifier.endsWith('@gmail.com')) {
        setState(() => _error = 'Email must end with @gmail.com.');
        return;
      }
      if (identifier.split('@').first.length < 4) {
        setState(() => _error = 'Email prefix must be at least 4 characters.');
        return;
      }
    }
    if (!isEmail && !RegExp(r'^\+?[0-9]{10,15}$').hasMatch(identifier)) {
      setState(() => _error = 'Please enter a valid phone number.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Use Local Express Server instead of Firebase Functions
      final isAndroid = !kIsWeb && Platform.isAndroid;
      final baseUrl = isAndroid ? 'http://10.0.2.2:3000' : 'http://localhost:3000';
      final url = Uri.parse('$baseUrl/sendOtp');

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': identifier}),
      );
      
      if (response.statusCode != 200) {
        final body = jsonDecode(response.body);
        throw Exception(body['error'] ?? 'Failed to send OTP.');
      }
      
      setState(() {
        _currentState = ForgotPasswordState.otp;
        _isLoading = false;
      });
      _startCooldown();
    } catch (e) {
      setState(() {
        _error = e.toString().contains('Exception:') ? e.toString().replaceAll('Exception: ', '') : 'An unexpected error occurred.';
        _isLoading = false;
      });
    }
  }

  Future<void> _verifyOtpAndReset() async {
    final identifier = _identifierCtrl.text.trim();
    final otp = _otpCtrl.text.trim();
    final newPassword = _newPasswordCtrl.text;
    final confirmPassword = _confirmPasswordCtrl.text;

    if (otp.isEmpty || newPassword.isEmpty) {
      setState(() => _error = 'Please fill all fields.');
      return;
    }
    
    final passwordRegExp = RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)[a-zA-Z\d\w\W]{8,}$');
    if (!passwordRegExp.hasMatch(newPassword)) {
      setState(() => _error = 'Password must be at least 8 chars, 1 uppercase, 1 lowercase, 1 number.');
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
      // Use Local Express Server
      final isAndroid = !kIsWeb && Platform.isAndroid;
      final baseUrl = isAndroid ? 'http://10.0.2.2:3000' : 'http://localhost:3000';
      final url = Uri.parse('$baseUrl/verifyOtpAndResetPassword');

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'identifier': identifier,
          'otp': otp,
          'newPassword': newPassword
        }),
      );

      if (response.statusCode != 200) {
         final body = jsonDecode(response.body);
         throw Exception(body['error'] ?? 'Invalid OTP or expired.');
      }

      setState(() {
        _currentState = ForgotPasswordState.success;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString().contains('Exception:') ? e.toString().replaceAll('Exception: ', '') : 'An unexpected error occurred.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: GlassConstants.scaffoldBg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 450),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: GlassCard(
              padding: const EdgeInsets.all(32),
              child: _buildContent(theme),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(ThemeData theme) {
    if (_currentState == ForgotPasswordState.success) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle_outline_rounded, size: 64, color: GlassConstants.neonGreen),
          const SizedBox(height: 24),
          Text('PASSWORD RESET', style: theme.textTheme.headlineSmall?.copyWith(color: GlassConstants.textPrimary)),
          const SizedBox(height: 16),
          const Text(
            'Your password has been successfully updated. You can now sign in with your new password.',
            textAlign: TextAlign.center,
            style: TextStyle(color: GlassConstants.textMuted),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => context.go(AppRoutes.signIn),
              child: const Text('BACK TO SIGN IN'),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: _isLoading ? null : () {
                if (_currentState == ForgotPasswordState.otp) {
                  setState(() {
                    _currentState = ForgotPasswordState.email;
                    _error = null;
                  });
                } else {
                  context.go(AppRoutes.signIn);
                }
              },
            ),
            const SizedBox(width: 8),
            Text('RECOVER PASSWORD', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 24),
        
        if (_currentState == ForgotPasswordState.email) ...[
          const Text('Enter your registered email address or phone number to receive a 6-digit OTP.', style: TextStyle(color: GlassConstants.textMuted)),
          const SizedBox(height: 24),
          TextField(
            controller: _identifierCtrl,
            enabled: !_isLoading,
            decoration: const InputDecoration(
              labelText: 'Email or Phone Number',
              prefixIcon: Icon(Icons.person_outline, size: 18),
            ),
            keyboardType: TextInputType.emailAddress,
          ),
        ],

        if (_currentState == ForgotPasswordState.otp) ...[
          Text('An OTP has been sent to ${_identifierCtrl.text}. It expires in 10 minutes.', style: const TextStyle(color: GlassConstants.textMuted)),
          const SizedBox(height: 24),
          TextField(
            controller: _otpCtrl,
            enabled: !_isLoading,
            decoration: const InputDecoration(
              labelText: '6-Digit OTP',
              prefixIcon: Icon(Icons.pin_outlined, size: 18),
            ),
            keyboardType: TextInputType.number,
            maxLength: 6,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _newPasswordCtrl,
            enabled: !_isLoading,
            obscureText: _obscurePw,
            decoration: InputDecoration(
              labelText: 'New Password',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
              suffixIcon: IconButton(
                icon: Icon(_obscurePw ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18),
                onPressed: () => setState(() => _obscurePw = !_obscurePw),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _confirmPasswordCtrl,
            enabled: !_isLoading,
            obscureText: _obscureConfirm,
            decoration: InputDecoration(
              labelText: 'Confirm Password',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
              suffixIcon: IconButton(
                icon: Icon(_obscureConfirm ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18),
                onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: (_isLoading || _cooldownSeconds > 0) ? null : _sendOtp,
              child: Text(_cooldownSeconds > 0 ? 'RESEND OTP IN ${_cooldownSeconds}S' : 'RESEND OTP'),
            ),
          ),
        ],

        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!, style: const TextStyle(color: GlassConstants.neonRed, fontSize: 13)),
        ],

        const SizedBox(height: 32),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading
                ? null
                : (_currentState == ForgotPasswordState.email ? _sendOtp : _verifyOtpAndReset),
            child: _isLoading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                : Text(_currentState == ForgotPasswordState.email ? 'SEND OTP' : 'RESET PASSWORD'),
          ),
        ),
      ],
    );
  }
}
