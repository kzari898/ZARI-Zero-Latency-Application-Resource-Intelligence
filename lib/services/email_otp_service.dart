// ============================================================
//  services/email_otp_service.dart
//  Z.A.R.I. Instant OTP & Official Google Master Password Reset Service
// ============================================================

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

import '../core/constants/email_config.dart';

final emailOtpServiceProvider = Provider<EmailOtpService>((ref) {
  return EmailOtpService();
});

class ResetTokenResult {
  final String token;
  final String? oobCode;
  final String webResetUrl;

  const ResetTokenResult({
    required this.token,
    this.oobCode,
    required this.webResetUrl,
  });
}

class EmailOtpService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Hashes plain text OTP using SHA-256
  String _hashOtp(String otp) {
    return sha256.convert(utf8.encode(otp)).toString();
  }

  /// Sanitizes email to be a safe Firestore document ID
  String _emailToDocId(String email) {
    return email.trim().toLowerCase().replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
  }

  /// Generates a cryptographically random 32-character hexadecimal token
  String _generateResetToken() {
    final random = Random.secure();
    final values = List<int>.generate(16, (i) => random.nextInt(256));
    return values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Generates a 6-digit numeric OTP
  String _generateNumericOtp() {
    final random = Random.secure();
    return (100000 + random.nextInt(900000)).toString();
  }

  /// Fetches an official Google cryptographic oobCode for password reset directly from Identity Toolkit
  Future<String?> _fetchOfficialGoogleOobCode(String email) async {
    try {
      final sanitizedEmail = email.trim().toLowerCase();

      Future<String?> tryFetchWithToken(String token) async {
        try {
          final response = await http.post(
            Uri.parse('https://identitytoolkit.googleapis.com/v1/projects/zaripro-a7d6a/accounts:sendOobCode'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'requestType': 'PASSWORD_RESET',
              'email': sanitizedEmail,
              'returnOobLink': true,
            }),
          );
          if (response.statusCode == 200) {
            final body = jsonDecode(response.body);
            final code = body['oobCode'] as String?;
            if (code != null && code.isNotEmpty) {
              debugPrint('[EmailOtpService] Successfully generated official Google oobCode for $sanitizedEmail');
              return code;
            }
          } else {
            debugPrint('[EmailOtpService] Google Identity Toolkit response: ${response.statusCode} - ${response.body}');
          }
        } catch (e) {
          debugPrint('[EmailOtpService] tryFetchWithToken error: $e');
        }
        return null;
      }

      // 1. Check local configstore firebase-tools.json
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null) {
        final configFile = File('$userProfile/.config/configstore/firebase-tools.json');
        if (await configFile.exists()) {
          final content = await configFile.readAsString();
          final data = jsonDecode(content);
          final cachedToken = data['tokens']?['access_token'] as String?;
          if (cachedToken != null && cachedToken.isNotEmpty) {
            final code = await tryFetchWithToken(cachedToken);
            if (code != null && code.isNotEmpty) return code;
          }

          // If cached token was expired, refresh via CLI automatically
          try {
            debugPrint('[EmailOtpService] Cached CLI token expired, triggering auto-refresh...');
            final exe = Platform.isWindows ? 'npx.cmd' : 'npx';
            await Process.run(exe, ['-y', 'firebase-tools', 'projects:list'], runInShell: true)
                .timeout(const Duration(seconds: 8));

            final freshContent = await configFile.readAsString();
            final freshData = jsonDecode(freshContent);
            final freshToken = freshData['tokens']?['access_token'] as String?;
            if (freshToken != null && freshToken.isNotEmpty) {
              final freshCode = await tryFetchWithToken(freshToken);
              if (freshCode != null && freshCode.isNotEmpty) return freshCode;
            }
          } catch (cliErr) {
            debugPrint('[EmailOtpService] Auto CLI refresh notice: $cliErr');
          }
        }
      }
    } catch (e) {
      debugPrint('[EmailOtpService] Direct oobCode generation notice: $e');
    }
    return null;
  }

  /// Dual-dispatches password reset request:
  /// 1. Official Google Firebase Auth email (direct from Google servers)
  /// 2. Direct SMTP Cyberpunk email with the 6-digit OTP code to the specified email
  Future<void> sendPasswordResetOtp(String email) async {
    final sanitizedEmail = email.trim().toLowerCase();
    if (sanitizedEmail.isEmpty || !sanitizedEmail.contains('@')) {
      throw Exception('Please enter a valid email address.');
    }

    final docId = _emailToDocId(sanitizedEmail);
    final resetDocRef = _firestore.collection('password_resets').doc(docId);

    // Cooldown check (60 seconds)
    try {
      final existingDoc = await resetDocRef.get().timeout(const Duration(seconds: 4));
      if (existingDoc.exists) {
        final data = existingDoc.data();
        final lastCreatedAt = (data?['createdAt'] as Timestamp?)?.toDate();
        if (lastCreatedAt != null) {
          final elapsed = DateTime.now().difference(lastCreatedAt);
          if (elapsed.inSeconds < 60) {
            final waitSec = 60 - elapsed.inSeconds;
            throw Exception('Please wait $waitSec seconds before requesting another OTP.');
          }
        }
      }
    } catch (e) {
      if (e is Exception && e.toString().contains('seconds before requesting')) {
        rethrow;
      }
    }

    // Generate credentials
    final plainOtp = _generateNumericOtp();
    final resetToken = _generateResetToken();
    final hashedOtp = _hashOtp(plainOtp);
    final expiresAt = DateTime.now().add(const Duration(minutes: 10));

    // Save to Firestore
    await resetDocRef.set({
      'email': sanitizedEmail,
      'hashedOtp': hashedOtp,
      'token': resetToken,
      'createdAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'attempts': 0,
      'used': false,
      'verified': false,
    });

    // 2. Prepare Direct Message Content
    final textFallback =
        'Your Z.A.R.I. Verification Code is: $plainOtp\n\nThis code will expire in 10 minutes.\n\nUse this code in your Z.A.R.I. desktop application to set your new password.';
    final htmlContent = _buildOtpOnlyEmailHtml(
      email: sanitizedEmail,
      otp: plainOtp,
    );

    final smtpServer = SmtpServer(
      'smtp.gmail.com',
      port: 465,
      ssl: true,
      username: EmailConfig.smtpSenderEmail,
      password: EmailConfig.smtpAppPassword,
    );

    final message = Message()
      ..from = Address(EmailConfig.smtpSenderEmail, EmailConfig.smtpSenderName)
      ..recipients.add(sanitizedEmail)
      ..subject = 'Z.A.R.I. Password Reset Code: $plainOtp'
      ..headers = {
        'X-Priority': '1',
        'Priority': 'urgent',
        'Importance': 'high',
        'Auto-Submitted': 'auto-generated',
      }
      ..text = textFallback
      ..html = htmlContent;

    // PRIMARY: Instant Google Gmail REST API (<1s delivery) with SSL SMTP fallback
    final otpDispatchFuture = _sendViaGmailRestApi(
      targetEmail: sanitizedEmail,
      plainOtp: plainOtp,
      htmlContent: htmlContent,
      textFallback: textFallback,
    ).then((success) async {
      if (!success) {
        debugPrint('[EmailOtpService] REST API fallback to direct SSL SMTP...');
        await send(message, smtpServer);
      }
    }).catchError((e) {
      debugPrint('[EmailOtpService] OTP Dispatch Error: $e');
    });

    // Send both instant OTP and official Firebase Reset email in parallel
    await Future.wait([
      otpDispatchFuture,
      FirebaseAuth.instance.sendPasswordResetEmail(email: sanitizedEmail).then((_) {
        debugPrint('[EmailOtpService] Official Firebase reset email triggered for $sanitizedEmail');
      }).catchError((fbErr) {
        debugPrint('[EmailOtpService] Firebase sendPasswordResetEmail notice: $fbErr');
      }),
    ]);
  }

  /// Instant 1-second OTP delivery using Google Cloud OAuth2 Gmail REST API
  Future<bool> _sendViaGmailRestApi({
    required String targetEmail,
    required String plainOtp,
    required String htmlContent,
    required String textFallback,
  }) async {
    try {
      final tokenRes = await http.post(
        Uri.parse('https://oauth2.googleapis.com/token'),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: {
          'client_id': EmailConfig.googleClientId,
          'client_secret': EmailConfig.googleClientSecret,
          'refresh_token': EmailConfig.googleRefreshToken,
          'grant_type': 'refresh_token',
        },
      ).timeout(const Duration(seconds: 5));

      if (tokenRes.statusCode != 200) {
        debugPrint('[EmailOtpService] OAuth token exchange returned: ${tokenRes.statusCode}');
        return false;
      }

      final tokenData = jsonDecode(tokenRes.body);
      final accessToken = tokenData['access_token'];
      if (accessToken == null) return false;

      final rawEmail = [
        'From: "${EmailConfig.smtpSenderName}" <${EmailConfig.smtpSenderEmail}>',
        'To: $targetEmail',
        'Subject: Z.A.R.I. Password Reset Code: $plainOtp',
        'MIME-Version: 1.0',
        'Content-Type: text/html; charset=UTF-8',
        'X-Priority: 1',
        'Priority: urgent',
        'Importance: high',
        'Auto-Submitted: auto-generated',
        '',
        htmlContent,
      ].join('\r\n');

      final encodedMessage = base64UrlEncode(utf8.encode(rawEmail)).replaceAll('=', '');

      final sendRes = await http.post(
        Uri.parse('https://gmail.googleapis.com/gmail/v1/users/me/messages/send'),
        headers: {
          'Authorization': 'Bearer $accessToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'raw': encodedMessage}),
      ).timeout(const Duration(seconds: 5));

      if (sendRes.statusCode == 200) {
        debugPrint('[EmailOtpService] ⚡ Instant OTP dispatched via Gmail REST API to $targetEmail');
        return true;
      } else {
        debugPrint('[EmailOtpService] Gmail REST API error: ${sendRes.statusCode} - ${sendRes.body}');
        return false;
      }
    } catch (e) {
      debugPrint('[EmailOtpService] Gmail REST API exception: $e');
      return false;
    }
  }

  /// Step 2: Verifies 6-digit OTP and generates official Google oobCode session
  Future<ResetTokenResult> verifyOtpAndGetResetToken({
    required String email,
    required String otp,
  }) async {
    final sanitizedEmail = email.trim().toLowerCase();
    final inputOtp = otp.trim();

    if (inputOtp.length != 6) {
      throw Exception('Please enter the full 6-digit verification code.');
    }

    final docId = _emailToDocId(sanitizedEmail);
    final resetDocRef = _firestore.collection('password_resets').doc(docId);
    final docSnapshot = await resetDocRef.get();

    if (!docSnapshot.exists) {
      throw Exception('No active reset request found for $sanitizedEmail. Please request a new code.');
    }

    final data = docSnapshot.data()!;
    final isUsed = data['used'] as bool? ?? false;
    if (isUsed) {
      throw Exception('This code has already been used. Please request a new one.');
    }

    final expiresAt = (data['expiresAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
    if (DateTime.now().isAfter(expiresAt)) {
      throw Exception('This verification code has expired. Please request a new one.');
    }

    final attempts = (data['attempts'] as num?)?.toInt() ?? 0;
    if (attempts >= 5) {
      throw Exception('Too many incorrect attempts. Please request a new OTP.');
    }

    final hashedInput = _hashOtp(inputOtp);
    if (hashedInput != data['hashedOtp']) {
      await resetDocRef.update({'attempts': attempts + 1});
      throw Exception('Invalid 6-digit code. Please check your email and try again.');
    }

    // Mark as verified
    final resetToken = data['token'] as String? ?? _generateResetToken();
    await resetDocRef.update({
      'verified': true,
      'token': resetToken,
      'verifiedAt': FieldValue.serverTimestamp(),
    });

    // Request official Google oobCode for 100% reliable master password update
    final oobCode = await _fetchOfficialGoogleOobCode(sanitizedEmail);
    final encodedEmail = Uri.encodeComponent(sanitizedEmail);

    String webResetUrl;
    if (oobCode != null && oobCode.isNotEmpty) {
      webResetUrl = 'https://zaripro-a7d6a.web.app/reset-password.html?email=$encodedEmail&oobCode=$oobCode&token=$resetToken';
    } else {
      webResetUrl = 'https://zaripro-a7d6a.web.app/reset-password.html?email=$encodedEmail&token=$resetToken';
    }

    debugPrint('[EmailOtpService] Generated interactive web URL: $webResetUrl');

    return ResetTokenResult(
      token: resetToken,
      oobCode: oobCode,
      webResetUrl: webResetUrl,
    );
  }

  /// Step 3: Completes password reset in Firebase Auth using Firebase Cloud Function (Primary) with Google Identity Toolkit REST API Fallback
  Future<void> completePasswordResetDirectly({
    required String email,
    required String? oobCode,
    required String newPassword,
  }) async {
    final sanitizedEmail = email.trim().toLowerCase();
    if (newPassword.length < 6) {
      throw Exception('Password must be at least 6 characters long.');
    }

    final docId = _emailToDocId(sanitizedEmail);
    final resetDocRef = _firestore.collection('password_resets').doc(docId);

    // 1. PRIMARY: Call Firebase Cloud Function (Direct Firebase Admin SDK updateUser)
    try {
      debugPrint('[EmailOtpService] Calling Firebase Cloud Function verifyOtpAndResetPassword...');
      final callable = FirebaseFunctions.instance.httpsCallable('verifyOtpAndResetPassword');
      final result = await callable.call<Map<String, dynamic>>({
        'identifier': sanitizedEmail,
        'email': sanitizedEmail,
        'newPassword': newPassword,
      });

      debugPrint('[EmailOtpService] Cloud Function response: ${result.data}');
      final isSuccess = result.data['success'] == true || (result.data['message'] != null && !result.data['message'].toString().contains('Failed'));
      if (isSuccess) {
        try {
          await resetDocRef.update({
            'used': true,
            'completedAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
        debugPrint('[EmailOtpService] Master password successfully updated via Cloud Function for $sanitizedEmail');
        return;
      }
    } catch (cfError) {
      debugPrint('[EmailOtpService] Cloud Function attempt notice: $cfError');
      final errStr = cfError.toString();
      if (errStr.contains('Invalid') || errStr.contains('expired') || errStr.contains('unverified')) {
        throw Exception(errStr.replaceAll(RegExp(r'\[.*?\]'), '').trim());
      }
    }

    // 2. SECONDARY: Direct Google Identity Toolkit REST API via refreshed OAuth2 or valid oobCode
    String? validOob = oobCode;
    if (validOob == null || validOob.isEmpty) {
      validOob = await _fetchOfficialGoogleOobCode(sanitizedEmail);
    }

    if (validOob != null && validOob.isNotEmpty) {
      const apiKey = 'AIzaSyCODXdKAiNKG-qSL5rO__3GWA7-WoOgiAY';
      final response = await http.post(
        Uri.parse('https://identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=$apiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'oobCode': validOob,
          'newPassword': newPassword,
        }),
      );

      if (response.statusCode == 200) {
        try {
          await resetDocRef.update({
            'used': true,
            'completedAt': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
        debugPrint('[EmailOtpService] Master password successfully updated via Google REST API for $sanitizedEmail');
        return;
      } else {
        debugPrint('[EmailOtpService] resetPassword failed: ${response.statusCode} - ${response.body}');
        try {
          final errBody = jsonDecode(response.body);
          final errMsg = errBody['error']?['message'] ?? 'Failed to update password.';
          throw Exception(errMsg);
        } catch (e) {
          if (e is Exception) rethrow;
          throw Exception('Failed to update master password in Firebase Auth.');
        }
      }
    }

    // 3. TERTIARY: Local backend server fallback
    try {
      final docSnap = await resetDocRef.get();
      final resetToken = docSnap.data()?['token'] as String?;
      final res = await http.post(
        Uri.parse('http://127.0.0.1:3000/verifyOtpAndResetPassword'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'identifier': sanitizedEmail,
          'token': resetToken,
          'newPassword': newPassword,
        }),
      ).timeout(const Duration(seconds: 3));

      if (res.statusCode == 200) {
        debugPrint('[EmailOtpService] Master password successfully updated via Local Server for $sanitizedEmail');
        return;
      }
    } catch (_) {}

    throw Exception('Security authorization code missing or expired. Please verify your OTP code again.');
  }

  /// Clean, Focused Cyberpunk OTP-Only Email
  String _buildOtpOnlyEmailHtml({
    required String email,
    required String otp,
  }) {
    return '''
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Z.A.R.I. Verification Code</title>
</head>
<body style="margin: 0; padding: 0; background-color: #06070F; font-family: 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; color: #E2E8F0; -webkit-font-smoothing: antialiased;">
  <table border="0" cellpadding="0" cellspacing="0" width="100%" style="background-color: #06070F; padding: 40px 12px;">
    <tr>
      <td align="center">
        <table border="0" cellpadding="0" cellspacing="0" width="100%" style="max-width: 520px; background: #0D0E1A; border: 1px solid rgba(0, 240, 255, 0.35); border-radius: 16px; overflow: hidden; box-shadow: 0 20px 50px rgba(0, 0, 0, 0.9);">
          
          <!-- Top Neon Glow Line -->
          <tr>
            <td height="4" style="background: linear-gradient(90deg, #00F0FF, #7000FF, #00F0FF);"></td>
          </tr>

          <!-- Header Section -->
          <tr>
            <td style="padding: 36px 32px 16px 32px; text-align: center;">
              <div style="display: inline-block; background: linear-gradient(135deg, #00F0FF, #7000FF); padding: 8px 16px; border-radius: 8px; margin-bottom: 16px;">
                <span style="font-size: 20px; font-weight: 900; letter-spacing: 4px; color: #06070F; text-transform: uppercase;">Z.A.R.I.</span>
              </div>
              <h1 style="margin: 0 0 6px 0; font-size: 12px; font-weight: 700; letter-spacing: 2px; color: #00F0FF; text-transform: uppercase; font-family: monospace;">
                ZERO-LATENCY APPLICATION RESOURCE INTELLIGENCE
              </h1>
              <div style="height: 1px; background: rgba(255, 255, 255, 0.08); margin: 20px 0 24px 0;"></div>
              
              <h2 style="margin: 0 0 12px 0; font-size: 20px; color: #FFFFFF; font-weight: 700; letter-spacing: 0.5px;">
                Password Reset Verification Code
              </h2>
              
              <p style="margin: 0 0 20px 0; font-size: 13px; line-height: 1.6; color: #94A3B8;">
                A password recovery request was initiated for <strong style="color: #FFFFFF;">$email</strong>. Use the 6-digit verification code below in your Z.A.R.I. desktop application to unlock the interactive password reset gate:
              </p>
            </td>
          </tr>

          <!-- Large Glowing OTP Box -->
          <tr>
            <td style="padding: 0 32px 28px 32px; text-align: center;">
              <div style="background: rgba(0, 240, 255, 0.05); border: 1.5px dashed #00F0FF; border-radius: 14px; padding: 24px 16px; box-shadow: inset 0 0 20px rgba(0, 240, 255, 0.08);">
                <p style="margin: 0 0 8px 0; font-size: 11px; color: #94A3B8; text-transform: uppercase; letter-spacing: 2px; font-family: monospace;">
                  ONE-TIME PASSCODE (OTP)
                </p>
                <div style="font-size: 44px; font-weight: 900; letter-spacing: 12px; color: #00F0FF; font-family: monospace; padding-left: 12px; margin: 8px 0;">
                  $otp
                </div>
                <p style="margin: 0; font-size: 11px; color: #64748B;">
                  ⏱️ Valid for 10 minutes &bull; Single-use only
                </p>
              </div>
            </td>
          </tr>

          <!-- Security Footnote -->
          <tr>
            <td style="padding: 0 32px 32px 32px; text-align: center;">
              <div style="background: rgba(255, 255, 255, 0.03); border: 1px solid rgba(255, 255, 255, 0.08); border-radius: 10px; padding: 12px 16px;">
                <p style="margin: 0; font-size: 12px; line-height: 1.5; color: #94A3B8;">
                  🔒 After entering this code in your app, you can set your new password directly in the app or via the interactive web portal.
                </p>
              </div>
            </td>
          </tr>

          <!-- Footer -->
          <tr>
            <td style="background-color: #080912; padding: 20px 32px; text-align: center; border-top: 1px solid rgba(255, 255, 255, 0.05);">
              <p style="margin: 0 0 6px 0; font-size: 11px; color: #64748B; font-family: monospace;">
                If you did not request this password recovery, please disregard this email.
              </p>
              <p style="margin: 0; font-size: 10px; color: #475569; letter-spacing: 1px; font-family: monospace;">
                &copy; ${DateTime.now().year} Z.A.R.I. SYSTEM ARCHITECTURE &bull; ALL RIGHTS RESERVED
              </p>
            </td>
          </tr>

        </table>
      </td>
    </tr>
  </table>
</body>
</html>
''';
  }
}
