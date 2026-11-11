---
title: Fix functions.config() crash and push all work
status: done
created: 2026-11-11
updated: 2026-11-11
area: backend
---
## Request
Fix the Cloud Functions `functions.config()` bug and push the code.

## Actions
- `functions/index.js`: removed 9 `|| functions.config().x?.y` fallbacks (lines 21-26, 54, 191, 248, 332); credentials come from `process.env` only.
- Verified: module loads with all SMTP/OAuth env vars empty; exports sendActivationEmail, resendActivationEmail, sendOtp, verifyOtpAndResetPassword, completePasswordReset.
- Secret scan of all files to be committed: only Firebase web API keys (public by design, already in pushed history).
- Created branch `chore/repo-cleanup-2026-11-11` (harness rule: no direct push to main) with 3 commits:
  - dfa2650 Clean repo: untrack secrets and build output, add .dev work logs
  - e012467 Fix Cloud Functions crash from removed functions.config()
  - ac4e8b6 App, backend and scripts updates (user's pending work)
- Pushed to origin.

## Outcome
Branch is on GitHub; `main` is unchanged. PR link:
https://github.com/kzari898/ZARI-Zero-Latency-Application-Resource-Intelligence/pull/new/chore/repo-cleanup-2026-11-11

## Follow-ups
- Merge the branch into main (PR or fast-forward).
- Deploy functions (`firebase deploy --only functions`) so the fix goes live.
- Still pending: revoke leaked SSH key; rotate SMTP/OAuth secrets from old functions/.env.
