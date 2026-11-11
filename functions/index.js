// ============================================================
//  functions/index.js
//  ZARI Cloud Functions: Real Email Verification & Auth
//  Nodemailer + SMTP / Google OAuth2 Integration
// ============================================================

require("dotenv").config();
const {onCall, HttpsError} = require("firebase-functions/v2/https");
const admin = require("firebase-admin");
const nodemailer = require("nodemailer");
const crypto = require("crypto");

admin.initializeApp();

/**
 * Creates and returns a Nodemailer Transporter supporting:
 * 1. Method A: Gmail SMTP App Password (Recommended)
 * 2. Method B: Google Cloud OAuth2 (Client ID, Secret, Refresh Token)
 * @return {object} Nodemailer transporter.
 */
function createTransporter() {
  const senderEmail = process.env.SMTP_SENDER_EMAIL || "noreply@zari.app";
  const appPassword = process.env.SMTP_PASSWORD;

  const clientId = process.env.GOOGLE_CLIENT_ID;
  const clientSecret = process.env.GOOGLE_CLIENT_SECRET;
  const refreshToken = process.env.GOOGLE_REFRESH_TOKEN;

  // Option 1 (preferred): Gmail SMTP with App Password
  if (appPassword) {
    return nodemailer.createTransport({
      service: "gmail",
      auth: {user: senderEmail, pass: appPassword},
    });
  }

  // Option 2: Google OAuth2. Gmail SMTP needs a refresh token minted with
  // the https://mail.google.com/ scope; a gmail.send-only token fails here.
  if (clientId && clientSecret && refreshToken) {
    return nodemailer.createTransport({
      service: "gmail",
      auth: {
        type: "OAuth2",
        user: senderEmail,
        clientId: clientId,
        clientSecret: clientSecret,
        refreshToken: refreshToken,
      },
    });
  }

  // Not configured: sendMail() will fail and callers report it.
  return nodemailer.createTransport({service: "gmail", auth: {user: senderEmail}});
}

const transporter = createTransporter();
const SENDER_NAME = process.env.SMTP_SENDER_NAME || "Z.A.R.I. Security";
const SENDER_EMAIL = process.env.SMTP_SENDER_EMAIL || "noreply@zari.app";

/**
 * Builds a futuristic, responsive HTML email template for Account Activation
 * @param {string} actionUrl Email verification link.
 * @param {string} userEmail Recipient address shown in the email.
 * @return {string} HTML body.
 */
function buildActivationEmailHtml(actionUrl, userEmail) {
  return `
  <!DOCTYPE html>
  <html>
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Activate Your ZARI Account</title>
  </head>
  <body style="margin: 0; padding: 0; background-color: #06070F; font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; color: #E2E8F0;">
    <table border="0" cellpadding="0" cellspacing="0" width="100%" style="background-color: #06070F; padding: 40px 10px;">
      <tr>
        <td align="center">
          <!-- Main Card -->
          <table border="0" cellpadding="0" cellspacing="0" width="100%" style="max-width: 540px; background: linear-gradient(145deg, #111322, #0D0E1A); border: 1px solid rgba(0, 240, 255, 0.2); border-radius: 16px; overflow: hidden; box-shadow: 0 10px 40px rgba(0, 0, 0, 0.8);">
            
            <!-- Header Glow Bar -->
            <tr>
              <td height="4" style="background: linear-gradient(90deg, #00F0FF, #7000FF, #00F0FF);"></td>
            </tr>

            <!-- Content Area -->
            <tr>
              <td style="padding: 40px 32px; text-align: center;">
                
                <!-- Logo Badge -->
                <table border="0" cellpadding="0" cellspacing="0" align="center" style="margin-bottom: 24px;">
                  <tr>
                    <td align="center" style="width: 56px; height: 56px; background: linear-gradient(135deg, #00F0FF, #7000FF); border-radius: 14px; color: #06070F; font-size: 28px; font-weight: 900; line-height: 56px; font-family: monospace;">
                      Z
                    </td>
                  </tr>
                </table>

                <h1 style="margin: 0 0 10px 0; font-size: 26px; font-weight: 800; letter-spacing: 4px; color: #FFFFFF; text-transform: uppercase;">
                  Z.A.R.I.
                </h1>
                <p style="margin: 0 0 24px 0; font-size: 11px; letter-spacing: 2px; color: #00F0FF; text-transform: uppercase; font-family: monospace;">
                  Zero-Latency Application Resource Intelligence
                </p>

                <div style="height: 1px; background: rgba(255, 255, 255, 0.08); margin: 20px 0 28px 0;"></div>

                <h2 style="margin: 0 0 12px 0; font-size: 18px; color: #FFFFFF; font-weight: 600;">
                  Confirm Your Email & Activate Account
                </h2>

                <p style="margin: 0 0 28px 0; font-size: 14px; line-height: 1.6; color: #94A3B8;">
                  Welcome to Z.A.R.I. To ensure system security and prevent unauthorized access, please verify your email address (<strong>${userEmail}</strong>) by clicking the button below.
                </p>

                <!-- Activation Button -->
                <table border="0" cellpadding="0" cellspacing="0" align="center" style="margin: 32px 0;">
                  <tr>
                    <td align="center" style="border-radius: 10px; background: linear-gradient(135deg, #00F0FF, #7000FF); box-shadow: 0 4px 20px rgba(0, 240, 255, 0.4);">
                      <a href="${actionUrl}" target="_blank" style="display: inline-block; padding: 15px 36px; font-size: 14px; font-weight: 700; letter-spacing: 1.5px; color: #06070F; text-decoration: none; text-transform: uppercase; font-family: monospace;">
                        ⚡ ACTIVATE ACCOUNT
                      </a>
                    </td>
                  </tr>
                </table>

                <p style="margin: 28px 0 0 0; font-size: 12px; line-height: 1.5; color: #64748B;">
                  If the button above does not work, copy and paste this link into your browser:<br>
                  <a href="${actionUrl}" style="color: #00F0FF; word-break: break-all; text-decoration: none;">${actionUrl}</a>
                </p>

                <div style="height: 1px; background: rgba(255, 255, 255, 0.08); margin: 30px 0 20px 0;"></div>

                <p style="margin: 0; font-size: 11px; color: #475569;">
                  If you did not sign up for Z.A.R.I., you can safely disregard this email. Your account will remain inactive.
                </p>

              </td>
            </tr>

            <!-- Footer -->
            <tr>
              <td style="background-color: #080912; padding: 16px; text-align: center; border-top: 1px solid rgba(255, 255, 255, 0.05);">
                <p style="margin: 0; font-size: 11px; color: #475569; letter-spacing: 1px; font-family: monospace;">
                  &copy; ${new Date().getFullYear()} Z.A.R.I. SYSTEM ARCHITECTURE &bull; ALL RIGHTS RESERVED
                </p>
              </td>
            </tr>

          </table>
        </td>
      </tr>
    </table>
  </body>
  </html>
  `;
}

/**
 * Callable Function: sendActivationEmail
 * Generates an email verification link and sends real branded HTML email via Nodemailer.
 */
exports.sendActivationEmail = onCall(async (request) => {
  const data = request.data || {};
  const email = data.email;
  if (!email || typeof email !== "string" || !email.includes("@")) {
    throw new HttpsError("invalid-argument", "A valid email address is required.");
  }

  try {
    // 1. Verify user exists in Firebase Auth
    const userRecord = await admin.auth().getUserByEmail(email);
    if (userRecord.emailVerified) {
      return {success: true, message: "Account is already verified."};
    }

    // Shared 60 second cooldown with resendActivationEmail (anti-spam)
    const cooldownRef = admin.firestore()
        .collection("activation_cooldowns").doc(userRecord.uid);
    const cooldown = await cooldownRef.get();
    if (cooldown.exists &&
        Date.now() - (cooldown.data().lastSent?.toMillis() || 0) < 60000) {
      throw new HttpsError("resource-exhausted",
          "Please wait 60 seconds before requesting another activation email.");
    }

    // 2. Generate secure Firebase email verification link
    const actionCodeSettings = {
      url: "https://zari-fyp.firebaseapp.com/__/auth/action", // Standard Firebase Auth Action URL
      handleCodeInApp: false,
    };

    let actionLink;
    try {
      actionLink = await admin.auth().generateEmailVerificationLink(email, actionCodeSettings);
    } catch (linkError) {
      // Fallback without actionCodeSettings
      actionLink = await admin.auth().generateEmailVerificationLink(email);
    }

    // 3. Compile email options
    const mailOptions = {
      from: `"${SENDER_NAME}" <${SENDER_EMAIL}>`,
      to: email,
      subject: "⚡ Activate Your Z.A.R.I. Account",
      text: `Welcome to Z.A.R.I. Please activate your account by opening this link: ${actionLink}`,
      html: buildActivationEmailHtml(actionLink, email),
    };

    // 4. Send real email using Nodemailer
    if (process.env.SMTP_PASSWORD || process.env.GOOGLE_REFRESH_TOKEN) {
      await transporter.sendMail(mailOptions);
      console.log(`[ZARI Mailer] Real activation email sent successfully to ${email}`);
      await cooldownRef.set({
        lastSent: admin.firestore.FieldValue.serverTimestamp(),
        email: email,
      });
    } else {
      console.warn(`[ZARI Mailer] SMTP credentials not set in functions/.env. Generated Link: ${actionLink}`);
    }

    return {
      success: true,
      message: "Activation email dispatched successfully.",
    };
  } catch (error) {
    console.error("sendActivationEmail error:", error);
    if (error instanceof HttpsError) throw error;
    throw new HttpsError("internal", error.message || "Failed to send activation email.");
  }
});

/**
 * Callable Function: resendActivationEmail
 * Rate-limited function to resend activation link for an unverified account.
 */
exports.resendActivationEmail = onCall(async (request) => {
  const data = request.data || {};
  const email = data.email;
  if (!email || typeof email !== "string" || !email.includes("@")) {
    throw new HttpsError("invalid-argument", "Valid email is required.");
  }

  try {
    const userRecord = await admin.auth().getUserByEmail(email);
    if (userRecord.emailVerified) {
      return {success: true, message: "Account is already verified. You can log in."};
    }

    // Rate limiting: 60 second cooldown per email
    const cooldownDocRef = admin.firestore().collection("activation_cooldowns").doc(userRecord.uid);
    const cooldownDoc = await cooldownDocRef.get();

    if (cooldownDoc.exists) {
      const lastSent = cooldownDoc.data().lastSent?.toMillis() || 0;
      if (Date.now() - lastSent < 60000) {
        throw new HttpsError(
            "resource-exhausted",
            "Please wait 60 seconds before requesting another activation email.",
        );
      }
    }

    const actionLink = await admin.auth().generateEmailVerificationLink(email);

    const mailOptions = {
      from: `"${SENDER_NAME}" <${SENDER_EMAIL}>`,
      to: email,
      subject: "⚡ Activate Your Z.A.R.I. Account (Resent)",
      text: `Please activate your Z.A.R.I. account by visiting: ${actionLink}`,
      html: buildActivationEmailHtml(actionLink, email),
    };

    if (process.env.SMTP_PASSWORD || process.env.GOOGLE_REFRESH_TOKEN) {
      await transporter.sendMail(mailOptions);
    } else {
      console.warn(`[ZARI Mailer] SMTP credentials not set. Activation Link: ${actionLink}`);
    }

    await cooldownDocRef.set({
      lastSent: admin.firestore.FieldValue.serverTimestamp(),
      email: email,
    });

    return {success: true, message: "A new activation email has been sent."};
  } catch (error) {
    console.error("resendActivationEmail error:", error);
    if (error instanceof HttpsError) throw error;
    throw new HttpsError("internal", error.message || "Failed to resend activation email.");
  }
});

// ── Password reset (server-only) ─────────────────────────────────
// Flow: sendOtp -> verifyResetOtp (returns one-time token) ->
// verifyOtpAndResetPassword (token or OTP + new password).
// password_resets/{docId} is only ever read or written here; the
// Firestore rules deny all client access to it.

const OTP_TTL_MS = 10 * 60 * 1000;
const TOKEN_TTL_MS = 10 * 60 * 1000;
const RESEND_COOLDOWN_MS = 60 * 1000;
const MAX_OTP_ATTEMPTS = 5;

/**
 * Normalises an email address.
 * @param {*} value raw input
 * @return {string} trimmed lower-case email, or "" if invalid
 */
function normaliseEmail(value) {
  const email = typeof value === "string" ? value.trim().toLowerCase() : "";
  return email.includes("@") ? email : "";
}

/**
 * Firestore doc id for an email's reset record.
 * @param {string} email normalised email
 * @return {string} doc id
 */
function resetDocId(email) {
  return email.replace(/[^a-z0-9_]/g, "_");
}

/**
 * SHA-256 hex digest.
 * @param {string} value input
 * @return {string} hex digest
 */
function sha256(value) {
  return crypto.createHash("sha256").update(value).digest("hex");
}

/**
 * Constant-time comparison of two hex digests.
 * @param {string} a digest
 * @param {string} b digest
 * @return {boolean} true if equal
 */
function safeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string") return false;
  const ba = Buffer.from(a);
  const bb = Buffer.from(b);
  return ba.length === bb.length && crypto.timingSafeEqual(ba, bb);
}

/**
 * Reads a Firestore Timestamp (or missing value) as epoch millis.
 * @param {*} ts timestamp
 * @return {number} millis, 0 when missing
 */
function toMillis(ts) {
  return ts && typeof ts.toMillis === "function" ? ts.toMillis() : 0;
}

/**
 * Whether outgoing email is configured.
 * @return {boolean} true if SMTP or OAuth credentials are set
 */
function mailConfigured() {
  return Boolean(process.env.SMTP_PASSWORD || process.env.GOOGLE_REFRESH_TOKEN);
}

/**
 * HTML body for the password reset code email.
 * @param {string} otp six-digit code
 * @return {string} html
 */
function buildOtpEmailHtml(otp) {
  return `<!DOCTYPE html><html><body style="margin:0;padding:32px 10px;` +
    `background:#06070F;font-family:Segoe UI,Arial,sans-serif;color:#E2E8F0;">` +
    `<div style="max-width:480px;margin:0 auto;background:#111322;` +
    `border:1px solid rgba(0,240,255,0.2);border-radius:16px;padding:32px;` +
    `text-align:center;">` +
    `<h1 style="margin:0 0 8px;letter-spacing:4px;color:#fff;">Z.A.R.I.</h1>` +
    `<p style="margin:0 0 24px;color:#94A3B8;">Your password reset code</p>` +
    `<div style="font-size:34px;letter-spacing:10px;font-weight:800;` +
    `color:#00F0FF;font-family:monospace;">${otp}</div>` +
    `<p style="margin:24px 0 0;font-size:12px;color:#64748B;">` +
    `Valid for 10 minutes. If you did not request this, ignore this email.` +
    `</p></div></body></html>`;
}

/**
 * Checks an OTP against a reset record, counting failed attempts.
 * @param {FirebaseFirestore.DocumentReference} ref reset doc
 * @param {object} d reset doc data
 * @param {string} otp code entered by the user
 */
async function assertOtp(ref, d, otp) {
  if ((d.attempts || 0) >= MAX_OTP_ATTEMPTS) {
    throw new HttpsError("resource-exhausted",
        "Too many incorrect codes. Please request a new one.");
  }
  if (!/^\d{6}$/.test(otp) || !safeEqual(sha256(otp), d.hashedOtp)) {
    await ref.update({attempts: admin.firestore.FieldValue.increment(1)});
    throw new HttpsError("invalid-argument",
        "Incorrect or expired verification code.");
  }
}

/**
 * Loads a live (unused, unexpired) reset record or throws.
 * @param {string} email normalised email
 * @return {Promise<{ref: object, d: object}>} doc ref and data
 */
async function loadLiveReset(email) {
  const ref = admin.firestore().collection("password_resets")
      .doc(resetDocId(email));
  const snap = await ref.get();
  const d = snap.exists ? snap.data() : null;
  if (!d || d.used || toMillis(d.expiresAt) < Date.now()) {
    throw new HttpsError("invalid-argument",
        "Incorrect or expired verification code. Please request a new one.");
  }
  return {ref, d};
}

/**
 * Callable: sendOtp({identifier}) - emails a 6-digit reset code.
 * Always answers the same way for unknown emails (no account probing).
 */
exports.sendOtp = onCall(async (request) => {
  const data = request.data || {};
  const email = normaliseEmail(data.identifier || data.email);
  if (!email) {
    throw new HttpsError("invalid-argument", "A valid email is required.");
  }
  const generic = {success: true, message: "If registered, a code was sent."};
  let user;
  try {
    user = await admin.auth().getUserByEmail(email);
  } catch (e) {
    if (e.code === "auth/user-not-found") return generic;
    throw new HttpsError("internal", "Could not start password reset.");
  }
  if (!mailConfigured()) {
    throw new HttpsError("failed-precondition",
        "Email delivery is not configured on the server.");
  }

  const ref = admin.firestore().collection("password_resets")
      .doc(resetDocId(email));
  const prev = await ref.get();
  if (prev.exists &&
      Date.now() - toMillis(prev.data().createdAt) < RESEND_COOLDOWN_MS) {
    throw new HttpsError("resource-exhausted",
        "Please wait 60 seconds before requesting another code.");
  }

  const otp = crypto.randomInt(100000, 1000000).toString();
  await ref.set({
    uid: user.uid,
    email: email,
    hashedOtp: sha256(otp),
    attempts: 0,
    used: false,
    createdAt: admin.firestore.Timestamp.now(),
    expiresAt: admin.firestore.Timestamp.fromMillis(Date.now() + OTP_TTL_MS),
  });

  await transporter.sendMail({
    from: `"${SENDER_NAME}" <${SENDER_EMAIL}>`,
    to: email,
    subject: "Z.A.R.I. - Password Reset Code",
    text: `Your Z.A.R.I. password reset code is ${otp}. ` +
      `It is valid for 10 minutes.`,
    html: buildOtpEmailHtml(otp),
  });
  return generic;
});

/**
 * Callable: verifyResetOtp({email, otp}) -> {token}.
 * The token is single-use and lets the client set the new password.
 */
exports.verifyResetOtp = onCall(async (request) => {
  const data = request.data || {};
  const email = normaliseEmail(data.email || data.identifier);
  const otp = data.otp ? data.otp.toString().trim() : "";
  if (!email || !otp) {
    throw new HttpsError("invalid-argument", "Email and code are required.");
  }
  const {ref, d} = await loadLiveReset(email);
  await assertOtp(ref, d, otp);

  const token = crypto.randomBytes(32).toString("hex");
  await ref.update({
    tokenHash: sha256(token),
    tokenExpiresAt:
      admin.firestore.Timestamp.fromMillis(Date.now() + TOKEN_TTL_MS),
  });
  return {success: true, token: token};
});

/**
 * Callable: verifyOtpAndResetPassword({email, token | otp, newPassword}).
 * Also exported as completePasswordReset.
 */
exports.verifyOtpAndResetPassword = onCall(async (request) => {
  const data = request.data || {};
  const email = normaliseEmail(data.email || data.identifier);
  const token = typeof data.token === "string" ? data.token : "";
  const otp = data.otp ? data.otp.toString().trim() : "";
  const newPassword = data.newPassword;
  if (!email || typeof newPassword !== "string" || newPassword.length < 6) {
    throw new HttpsError("invalid-argument",
        "A valid email and a new password (6+ characters) are required.");
  }
  if (!token && !otp) {
    throw new HttpsError("invalid-argument", "Verification is required.");
  }

  const {ref, d} = await loadLiveReset(email);
  if (token) {
    if (!safeEqual(sha256(token), d.tokenHash) ||
        toMillis(d.tokenExpiresAt) < Date.now()) {
      throw new HttpsError("invalid-argument",
          "Reset session expired. Please request a new code.");
    }
  } else {
    await assertOtp(ref, d, otp);
  }

  let user;
  try {
    user = await admin.auth().getUserByEmail(email);
  } catch (e) {
    throw new HttpsError("not-found", "User account not found.");
  }
  if (user.uid !== d.uid) {
    throw new HttpsError("invalid-argument", "Reset session mismatch.");
  }

  await admin.auth().updateUser(user.uid, {password: newPassword});
  await ref.update({
    used: true,
    tokenHash: admin.firestore.FieldValue.delete(),
    completedAt: admin.firestore.Timestamp.now(),
  });
  return {success: true, message: "Password updated successfully."};
});

exports.completePasswordReset = exports.verifyOtpAndResetPassword;
