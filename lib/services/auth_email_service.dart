// ============================================================
//  services/auth_email_service.dart
//  Account activation + password reset emails WITHOUT Cloud Functions.
//
//  Uses Firebase Authentication's own email sender through the
//  Identity Toolkit REST API (the same calls the Firebase SDKs make).
//  Works on the free Spark plan, on every platform (incl. Windows),
//  needs no server and no mail credentials:
//    - Firebase sends the email (templates: Firebase console >
//      Authentication > Templates).
//    - The link opens Firebase's hosted page
//      https://zaripro-a7d6a.firebaseapp.com/__/auth/action, which
//      verifies the email or lets the user set a new password.
//  The API key is the public web key already shipped in
//  firebase_options.dart; it identifies the project, it is not a secret.
// ============================================================

import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../firebase_options.dart';

final authEmailServiceProvider = Provider<AuthEmailService>((ref) => AuthEmailService());

/// A user-facing failure (message is safe to show as-is).
class AuthEmailException implements Exception {
  final String code;
  final String message;
  const AuthEmailException(this.code, this.message);
  @override
  String toString() => message;
}

class AuthEmailService {
  AuthEmailService({http.Client? client, String? apiKey, FirebaseAuth? auth})
      : _client = client ?? http.Client(),
        _apiKeyOverride = apiKey,
        _authOverride = auth;

  final http.Client _client;
  final String? _apiKeyOverride;
  final FirebaseAuth? _authOverride;

  static const _base = 'https://identitytoolkit.googleapis.com/v1/accounts';
  static const _timeout = Duration(seconds: 20);

  String get _apiKey => _apiKeyOverride ?? DefaultFirebaseOptions.currentPlatform.apiKey;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  static String normaliseEmail(String email) => email.trim().toLowerCase();
  static bool isValidEmail(String email) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());

  // ── Password reset ─────────────────────────────────────────

  /// Emails a password-reset link. To avoid revealing which emails have
  /// accounts, this succeeds for unknown addresses too.
  Future<void> sendPasswordResetEmail(String email) async {
    final e = normaliseEmail(email);
    if (!isValidEmail(e)) {
      throw const AuthEmailException('INVALID_EMAIL', 'Please enter a valid email address.');
    }
    try {
      await _post('sendOobCode', {'requestType': 'PASSWORD_RESET', 'email': e});
    } on AuthEmailException catch (err) {
      // Only when email-enumeration protection is off does Firebase say this.
      if (err.code == 'EMAIL_NOT_FOUND') return;
      rethrow;
    }
  }

  // ── Account activation (email verification) ────────────────

  /// Emails a verification link to the signed-in user.
  Future<void> sendVerificationToCurrentUser() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthEmailException('NO_USER', 'Please sign in first, then resend the activation email.');
    }
    if (user.emailVerified) {
      throw const AuthEmailException('ALREADY_VERIFIED', 'This email is already activated.');
    }
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw const AuthEmailException('NO_USER', 'Session expired. Please sign in again.');
    }
    await sendVerificationWithIdToken(idToken);
  }

  /// For screens where the user is signed out (e.g. sign-in blocked an
  /// unverified account): exchanges the typed email+password for a
  /// short-lived token over REST, without signing the app in, then sends
  /// the verification link.
  Future<void> sendVerificationWithCredentials(String email, String password) async {
    final e = normaliseEmail(email);
    if (!isValidEmail(e)) {
      throw const AuthEmailException('INVALID_EMAIL', 'Please enter a valid email address.');
    }
    if (password.isEmpty) {
      throw const AuthEmailException('MISSING_PASSWORD', 'Enter your password to resend the activation email.');
    }
    final res = await _post('signInWithPassword',
        {'email': e, 'password': password, 'returnSecureToken': true});
    final idToken = res['idToken'];
    if (idToken is! String || idToken.isEmpty) {
      throw const AuthEmailException('UNKNOWN', 'Could not confirm your account. Please try again.');
    }
    await sendVerificationWithIdToken(idToken);
  }

  Future<void> sendVerificationWithIdToken(String idToken) =>
      _post('sendOobCode', {'requestType': 'VERIFY_EMAIL', 'idToken': idToken});

  // ── HTTP ───────────────────────────────────────────────────

  Future<Map<String, dynamic>> _post(String method, Map<String, dynamic> body) async {
    final uri = Uri.parse('$_base:$method?key=$_apiKey');
    final http.Response res;
    try {
      res = await _client
          .post(uri, headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(_timeout);
    } on TimeoutException {
      throw const AuthEmailException('NETWORK', 'The server took too long to respond. Please try again.');
    } catch (_) {
      throw const AuthEmailException('NETWORK', 'Could not reach the server. Check your internet connection.');
    }

    Map<String, dynamic> json = const {};
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) json = decoded;
    } catch (_) {/* non-JSON body: handled below */}

    if (res.statusCode >= 200 && res.statusCode < 300) return json;

    final raw = (json['error'] is Map ? json['error']['message'] : null) as String? ?? 'HTTP_${res.statusCode}';
    // Firebase sometimes appends detail: "TOO_MANY_ATTEMPTS_TRY_LATER : ..."
    final code = raw.split(' ').first.trim();
    throw AuthEmailException(code, friendlyMessage(code));
  }

  static String friendlyMessage(String code) {
    switch (code) {
      case 'INVALID_EMAIL':
        return 'Please enter a valid email address.';
      case 'EMAIL_NOT_FOUND':
      case 'INVALID_PASSWORD':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Incorrect email or password.';
      case 'USER_DISABLED':
        return 'This account has been disabled.';
      case 'TOO_MANY_ATTEMPTS_TRY_LATER':
        return 'Too many requests. Please wait a few minutes and try again.';
      case 'INVALID_ID_TOKEN':
      case 'TOKEN_EXPIRED':
      case 'USER_NOT_FOUND':
        return 'Your session expired. Please sign in again.';
      case 'OPERATION_NOT_ALLOWED':
        return 'Email sign-in is disabled for this project.';
      default:
        return 'Something went wrong ($code). Please try again.';
    }
  }
}
