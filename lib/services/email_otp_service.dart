// ============================================================
//  services/email_otp_service.dart
//  Z.A.R.I. password reset client.
//
//  All OTP generation, checking, email sending and the password
//  change itself run in Cloud Functions (functions/index.js).
//  The app holds no mail credentials and never touches the
//  password_resets collection directly.
// ============================================================

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final emailOtpServiceProvider = Provider<EmailOtpService>((ref) {
  return EmailOtpService();
});

/// One-time token returned after a correct OTP; used to set the new password.
class ResetTokenResult {
  final String token;

  const ResetTokenResult({required this.token});
}

class EmailOtpService {
  EmailOtpService({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  static String _normalise(String email) => email.trim().toLowerCase();

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    try {
      final result = await _functions
          .httpsCallable(name)
          .call<Map<String, dynamic>>(data)
          .timeout(const Duration(seconds: 20));
      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (e) {
      throw Exception(e.message ?? 'Request failed. Please try again.');
    } catch (_) {
      throw Exception('Could not reach the server. Check your connection.');
    }
  }

  /// Step 1: ask the server to email a 6-digit code.
  Future<void> sendPasswordResetOtp(String email) async {
    final e = _normalise(email);
    if (e.isEmpty || !e.contains('@')) {
      throw Exception('Please enter a valid email address.');
    }
    await _call('sendOtp', {'identifier': e});
  }

  /// Step 2: check the code; returns a single-use reset token.
  Future<ResetTokenResult> verifyOtpAndGetResetToken({
    required String email,
    required String otp,
  }) async {
    final data = await _call('verifyResetOtp', {
      'email': _normalise(email),
      'otp': otp.trim(),
    });
    final token = data['token'];
    if (token is! String || token.isEmpty) {
      throw Exception('Verification failed. Please request a new code.');
    }
    return ResetTokenResult(token: token);
  }

  /// Step 3: set the new password using the token from step 2.
  Future<void> completePasswordReset({
    required String email,
    required String token,
    required String newPassword,
  }) async {
    await _call('verifyOtpAndResetPassword', {
      'email': _normalise(email),
      'token': token,
      'newPassword': newPassword,
    });
  }
}
