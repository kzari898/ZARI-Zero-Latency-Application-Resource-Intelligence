---
title: Project review - fixes, approach changes, feature ideas
status: done
created: 2026-11-11
updated: 2026-11-11
area: review
---
## Request
Review the project: what features to add, what to fix, which approaches to change.

## Actions
Read only: firestore.rules, lib/core/constants/email_config.dart (values not copied), lib/services/email_otp_service.dart,
functions/index.js, backend/server.js, scripts/train_model.py, scripts/auto_retrain_service.py,
ZariBackend/PredictionEngine.cs, file sizes across lib/ and ZariBackend/, test/.

## Outcome
Critical:
1. email_config.dart hardcodes Gmail app password + Google OAuth client secret + refresh token; tracked and on GitHub since e4b5828.
2. firestore.rules: users/ and password_resets/ are `allow read, write: if true`.
3. Password reset has 3 implementations (client-side Identity Toolkit using the dev's firebase-tools CLI token, local Express :3000, Cloud Functions).
ML:
4. C# PredictionEngine uses cosine similarity to class centroids, not the RF/TFLite model whose accuracy is reported.
5. Random train_test_split on time-series snapshots -> leakage, inflated accuracy.
6. No app-sequence features (previous app, time since switch); sin/cos hour only in RF, not deployed model.
Structure: 4 screens > 1,000 lines; no C# tests; no CI; README is Flutter boilerplate.
Features: preload hit-rate + measured launch-time savings; implicit feedback loop; top-3 metrics.

## Follow-ups
Awaiting user choice of what to implement.
