---
title: Secure password reset - server-only OTP, locked Firestore rules, remove client secrets
status: blocked
created: 2026-11-11
updated: 2026-11-12
area: backend
---
## Request
Explain and fix review items 1-3 (hardcoded credentials, open Firestore rules, three reset implementations) where no user input is needed.

## Actions
- Found: Cloud Functions used v1 `(data, context)` signatures but firebase-functions v7 runs them as v2 `(request)`, so every callable rejected every call.
- `functions/index.js`: migrated to `onCall`/`HttpsError` from `firebase-functions/v2/https`; rewrote reset flow:
  `sendOtp` (crypto.randomInt, hashed OTP, 60s cooldown, no account probing) -> new `verifyResetOtp` (max 5 attempts, timing-safe compare, single-use 10-min token) -> `verifyOtpAndResetPassword` (token or OTP; removed the `verified === true` bypass and query fallbacks). `sendActivationEmail` now shares the 60s cooldown and skips verified users.
- Tested with an in-memory Firestore/Auth/mailer mock (no Java for emulator): 13/13 checks pass.
- `lib/services/email_otp_service.dart`: rewritten as a thin client of the callables (no SMTP, no OAuth secrets, no Firestore access, no firebase-tools token, no localhost:3000).
- `lib/screens/auth/forgot_password_screen.dart`: uses the reset token.
- Deleted `lib/core/constants/email_config.dart` (hardcoded Gmail app password, OAuth client secret, refresh token).
- `firestore.rules`: users/{uid}/** owner-only; everything else denied (removed `if true` and the any-signed-in catch-all).
- Moved `backend/` (Express reset server) and `public/reset-password.html` (client-side reset portal) to `.dev/rough/legacy/`; removed the portal link from `public/index.html`.
- flutter analyze: no issues; flutter test: 33/33 pass.

- User put new credentials in functions/.env. Verified (values not printed): all 6 set, none equal to the leaked values.
- Gmail check (transporter.verify, no mail sent): app password OK; OAuth2 fails because the refresh token only has the gmail.send scope (SMTP needs https://mail.google.com/).
- `createTransporter()` now prefers the app password, OAuth2 as fallback. Re-verified: functions log in to Gmail OK; 13/13 reset checks pass.
- Firebase CLI logged in; current project zaripro-a7d6a.

- Committed as 694dcfd on branch improve/security-ml-reliability (also dropped unused mailer/crypto packages).
- `firebase deploy --only firestore:rules,hosting`: done, live.
- `firebase deploy --only functions`: refused, project zaripro-a7d6a is on the Spark plan and Cloud Functions need Blaze. `firebase functions:list` shows no functions deployed at all.

## Outcome
Firestore rules (owner-only) and hosting are live. Reset/activation Cloud Functions are not deployed, so password reset and activation emails do not work in production.

## Follow-ups (need user)
- 2026-11-12: superseded for the app. Activation and reset now use Firebase Auth's own emails (no functions): see backend/2026-11-12-auth-emails-without-blaze.md. Blaze is only needed to bring back the 6-digit OTP flow.
- Old OAuth client secret: confirm it was reset in Google Cloud Console (new value is in .env).
