---
title: Activation + password reset emails without Blaze (Firebase Auth mailer)
status: done
created: 2026-11-12
updated: 2026-11-12
area: backend
---
## Request
Make account activation email and password reset work without upgrading Firebase to Blaze (Cloud Functions cannot be deployed on Spark).

## Actions
- Probed on Spark: Identity Toolkit `accounts:sendOobCode` PASSWORD_RESET -> 200; Firebase hosted action page `/__/auth/action?mode=...` -> 200 (503 only without params). Live end-to-end: temp user `zari-probe-<ts>@example.com` signUp -> VERIFY_EMAIL 200 -> PASSWORD_RESET 200 -> deleted (200).
- New `lib/services/auth_email_service.dart`: REST client for sendOobCode (PASSWORD_RESET, VERIFY_EMAIL) and signInWithPassword (token for signed-out resend, does not sign the app in); friendly error mapping; unknown email treated as success.
- `lib/services/firebase_service.dart`: `sendActivationEmail()` / `sendPasswordReset()` use it; removed Cloud Functions calls and `resendActivationEmail`.
- `lib/screens/auth/forgot_password_screen.dart`: rewritten from 3-step OTP to 2-step reset link (request -> check email, resend 60 s cooldown).
- `create_account_screen.dart`: shows an error if the activation email fails (was swallowed); text updated.
- `onboarding_screen.dart`: resend used to do nothing (user already signed out); now uses email+password via `sendVerificationWithCredentials`.
- `account_security_screen.dart`: uses `sendActivationEmail()`.
- Moved `lib/services/email_otp_service.dart` to `.dev/rough/legacy/`; removed `cloud_functions` from pubspec.yaml.
- Tests: `test/services/auth_email_service_test.dart` (8, MockClient). flutter analyze clean; flutter test 45/45.

## Outcome
Activation and reset emails are sent by Firebase Auth on the Spark plan; reset is link-based (Firebase hosted page) instead of a 6-digit code. functions/index.js kept for a future Blaze move.
Not tested: the Flutter UI flow on Windows by hand (needs a real inbox).

## Follow-ups
- User: test with a real inbox (create account, resend, forgot password); check spam.
- Optional (Firebase console > Authentication > Templates): sender name, subject, message text; SMTP settings to send from own Gmail for better deliverability.
