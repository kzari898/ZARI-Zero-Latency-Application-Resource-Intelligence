---
title: Make sure sign-up emails are real (pre-check + enforced verification)
status: done
created: 2026-11-12
updated: 2026-11-12
area: backend
---
## Request
Users must use a real email: when someone enters an email it has to be verified as an actual address.

## Actions
- Found: router guard only checked "signed in", not `emailVerified`; an unverified (fake-email) account could reach the dashboard after an app restart. Sign-up validation was only "contains @ and .".
- New `lib/services/email_address_validator.dart`: format check, typo suggestions (gmial.com -> gmail.com), disposable-domain blocklist, DNS MX lookup via DNS-over-HTTPS (dns.google, fallback cloudflare-dns.com; domain only), Null MX ("0 .") and NXDOMAIN refused, DNS unreachable -> skipped (not blocked).
- `create_account_screen.dart`: form validator uses offline checks; full check (incl. MX) runs before the Firebase account is created; "Use it" button applies a typo fix.
- `core/router/app_router.dart`: protected routes and profile setup need a verified email; signed-in unverified -> sign-in.
- `onboarding_screen.dart` (sign-in route): on open, reloads the user; verified -> dashboard; else signs out, prefills email, explains, shows resend.
- Tests: `test/services/email_address_validator_test.dart` (16, fake DNS). flutter analyze clean; flutter test 61/61.
- Live DNS check: github.com -> MX ok; example.com -> "0 ." (refused); nonexistent domain -> Status 3 (refused). Cloudflare JSON shape identical.

## Outcome
Fake domains, typos and throw-away inboxes are stopped before an account is made; every account must click the emailed link before it can use the app. A single mailbox's existence cannot be checked without sending (providers hide it); the verification link is that proof.

- Pushed: secret scan of main..branch clean; `improve/security-ml-reliability` fast-forwarded into main (c1e8873..0dfb091) and pushed to origin. functions/.env still on disk (untracked). CI status not checked (gh CLI not installed).

## Follow-ups
- User: check the first CI run on GitHub (Actions tab).
- User: real-inbox test (sign up, restart app before clicking link -> should land on sign-in with resend).
- Unverified accounts that never click stay in Firebase Auth (cleanup needs Admin SDK / Blaze, or manual delete in console).
