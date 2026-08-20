// ============================================================
//  functions/index.js
//  ZARI Cloud Functions: Real Email Verification & Auth
//  Nodemailer + SMTP / Google OAuth2 Integration
// ============================================================

require("dotenv").config();
const functions = require("firebase-functions");
const admin = require("firebase-admin");
const nodemailer = require("nodemailer");
const crypto = require("crypto");

admin.initializeApp();

/**
 * Creates and returns a Nodemailer Transporter supporting:
 * 1. Method A: Gmail SMTP App Password (Recommended)
 * 2. Method B: Google Cloud OAuth2 (Client ID, Secret, Refresh Token)
 */
function createTransporter() {
  const senderEmail = process.env.SMTP_SENDER_EMAIL || functions.config().smtp?.email || "noreply@zari.app";
  const appPassword = process.env.SMTP_PASSWORD || functions.config().smtp?.password;
  
  const clientId = process.env.GOOGLE_CLIENT_ID || functions.config().google?.client_id;
  const clientSecret = process.env.GOOGLE_CLIENT_SECRET || functions.config().google?.client_secret;
  const refreshToken = process.env.GOOGLE_REFRESH_TOKEN || functions.config().google?.refresh_token;

  // Option 2: Google OAuth2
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

  // Option 1: Standard SMTP with App Password
  return nodemailer.createTransport({
    service: "gmail",
    auth: {
      user: senderEmail,
      pass: appPassword,
    },
  });
}

const transporter = createTransporter();
const SENDER_NAME = process.env.SMTP_SENDER_NAME || "Z.A.R.I. Security";
const SENDER_EMAIL = process.env.SMTP_SENDER_EMAIL || functions.config().smtp?.email || "noreply@zari.app";

/**
 * Builds a futuristic, responsive HTML email template for Account Activation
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
exports.sendActivationEmail = functions.https.onCall(async (data, context) => {
  const email = data.email;
  if (!email || typeof email !== "string" || !email.includes("@")) {
    throw new functions.https.HttpsError("invalid-argument", "A valid email address is required.");
  }

  try {
    // 1. Verify user exists in Firebase Auth
    const userRecord = await admin.auth().getUserByEmail(email);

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
    if (process.env.SMTP_PASSWORD || functions.config().smtp?.password || process.env.GOOGLE_REFRESH_TOKEN) {
      await transporter.sendMail(mailOptions);
      console.log(`[ZARI Mailer] Real activation email sent successfully to ${email}`);
    } else {
      console.warn(`[ZARI Mailer] SMTP credentials not set in functions/.env. Generated Link: ${actionLink}`);
    }

    return {
      success: true,
      message: "Activation email dispatched successfully.",
    };
  } catch (error) {
    console.error("sendActivationEmail error:", error);
    throw new functions.https.HttpsError("internal", error.message || "Failed to send activation email.");
  }
});

/**
 * Callable Function: resendActivationEmail
 * Rate-limited function to resend activation link for an unverified account.
 */
exports.resendActivationEmail = functions.https.onCall(async (data, context) => {
  const email = data.email;
  if (!email || typeof email !== "string" || !email.includes("@")) {
    throw new functions.https.HttpsError("invalid-argument", "Valid email is required.");
  }

  try {
    const userRecord = await admin.auth().getUserByEmail(email);
    if (userRecord.emailVerified) {
      return { success: true, message: "Account is already verified. You can log in." };
    }

    // Rate limiting: 60 second cooldown per email
    const cooldownDocRef = admin.firestore().collection("activation_cooldowns").doc(userRecord.uid);
    const cooldownDoc = await cooldownDocRef.get();

    if (cooldownDoc.exists) {
      const lastSent = cooldownDoc.data().lastSent?.toMillis() || 0;
      if (Date.now() - lastSent < 60000) {
        throw new functions.https.HttpsError(
          "resource-exhausted",
          "Please wait 60 seconds before requesting another activation email."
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

    if (process.env.SMTP_PASSWORD || functions.config().smtp?.password || process.env.GOOGLE_REFRESH_TOKEN) {
      await transporter.sendMail(mailOptions);
    } else {
      console.warn(`[ZARI Mailer] SMTP credentials not set. Activation Link: ${actionLink}`);
    }

    await cooldownDocRef.set({
      lastSent: admin.firestore.FieldValue.serverTimestamp(),
      email: email,
    });

    return { success: true, message: "A new activation email has been sent." };
  } catch (error) {
    console.error("resendActivationEmail error:", error);
    if (error instanceof functions.https.HttpsError) throw error;
    throw new functions.https.HttpsError("internal", error.message || "Failed to resend activation email.");
  }
});

/**
 * Callable Function: sendOtp (Password Reset)
 */
exports.sendOtp = functions.https.onCall(async (data, context) => {
  const identifier = data.identifier;
  if (!identifier || typeof identifier !== "string") {
    throw new functions.https.HttpsError("invalid-argument", "Valid email is required.");
  }

  const isEmail = identifier.includes("@");

  try {
    let userRecord;
    try {
      if (isEmail) {
        userRecord = await admin.auth().getUserByEmail(identifier);
      } else {
        userRecord = await admin.auth().getUserByPhoneNumber(identifier);
      }
    } catch (e) {
      if (e.code === "auth/user-not-found") {
        return { success: true, message: "If registered, an OTP will be sent." };
      }
      throw e;
    }

    const recentResets = await admin.firestore()
      .collection("password_resets")
      .where("uid", "==", userRecord.uid)
      .where("createdAt", ">", admin.firestore.Timestamp.fromMillis(Date.now() - 60000))
      .get();

    if (!recentResets.empty) {
      throw new functions.https.HttpsError("resource-exhausted", "Please wait 60 seconds before requesting another OTP.");
    }

    const plainOtp = Math.floor(100000 + Math.random() * 900000).toString();
    const hashedOtp = crypto.createHash("sha256").update(plainOtp).digest("hex");
    const expiresAt = admin.firestore.Timestamp.fromMillis(Date.now() + 10 * 60000);

    await admin.firestore().collection("password_resets").add({
      uid: userRecord.uid,
      identifier: identifier,
      hashedOtp: hashedOtp,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      expiresAt: expiresAt,
      used: false,
    });

    if (isEmail) {
      const mailOptions = {
        from: `"${SENDER_NAME}" <${SENDER_EMAIL}>`,
        to: identifier,
        subject: "Z.A.R.I. - Password Reset Code",
        text: `Your password reset code is: ${plainOtp}. Valid for 10 minutes.`,
        html: `
          <div style="font-family: Arial, sans-serif; padding: 24px; background: #0D0E1A; color: #FFF; border-radius: 12px;">
            <h2 style="color: #00F0FF;">Z.A.R.I. Password Reset</h2>
            <p>Your one-time verification code is:</p>
            <h1 style="letter-spacing: 6px; color: #7000FF; font-size: 32px;">${plainOtp}</h1>
            <p style="color: #94A3B8;">This code expires in 10 minutes. Do not share this with anyone.</p>
          </div>
        `,
      };

      if (process.env.SMTP_PASSWORD || functions.config().smtp?.password || process.env.GOOGLE_REFRESH_TOKEN) {
        await transporter.sendMail(mailOptions);
      }
    }

    return { success: true, message: "OTP sent successfully." };
  } catch (error) {
    console.error("sendOtp error:", error);
    if (error instanceof functions.https.HttpsError) throw error;
    throw new functions.https.HttpsError("internal", error.message || "Failed to send OTP.");
  }
});

/**
 * Callable Function: verifyOtpAndResetPassword / completePasswordReset
 */
exports.verifyOtpAndResetPassword = functions.https.onCall(async (data, context) => {
  const identifier = (data.identifier || data.email || "").trim().toLowerCase();
  const otp = data.otp ? data.otp.toString().trim() : null;
  const resetToken = data.token || data.resetToken;
  const newPassword = data.newPassword;

  if (!identifier || !newPassword || newPassword.length < 6) {
    throw new functions.https.HttpsError("invalid-argument", "Valid identifier and a new password (at least 6 characters) are required.");
  }

  const isEmail = identifier.includes("@");

  try {
    let userRecord;
    try {
      if (isEmail) {
        userRecord = await admin.auth().getUserByEmail(identifier);
      } else {
        userRecord = await admin.auth().getUserByPhoneNumber(identifier);
      }
    } catch (e) {
      throw new functions.https.HttpsError("not-found", "User account not found.");
    }

    const docId = identifier.replace(/[^a-zA-Z0-9_]/g, "_");
    let validDocRef = null;

    // 1. Check direct doc ID in password_resets
    const directDocRef = admin.firestore().collection("password_resets").doc(docId);
    const directDoc = await directDocRef.get();

    if (directDoc.exists) {
      const d = directDoc.data();
      const expiresAt = d.expiresAt ? (d.expiresAt.toMillis ? d.expiresAt.toMillis() : new Date(d.expiresAt).getTime()) : 0;
      const notExpired = expiresAt > Date.now();

      if (!d.used && notExpired) {
        if (otp) {
          const hashedOtp = crypto.createHash("sha256").update(otp).digest("hex");
          if (hashedOtp === d.hashedOtp) {
            validDocRef = directDocRef;
          }
        } else if (resetToken && d.token === resetToken) {
          validDocRef = directDocRef;
        } else if (d.verified === true) {
          validDocRef = directDocRef;
        }
      }
    }

    // 2. Query fallback if not matched by doc ID
    if (!validDocRef) {
      const querySnapshot = await admin.firestore().collection("password_resets")
        .where("email", "==", identifier)
        .where("used", "==", false)
        .get();

      querySnapshot.forEach((doc) => {
        const d = doc.data();
        const expiresAt = d.expiresAt ? (d.expiresAt.toMillis ? d.expiresAt.toMillis() : new Date(d.expiresAt).getTime()) : 0;
        if (expiresAt > Date.now()) {
          if (otp) {
            const hashedOtp = crypto.createHash("sha256").update(otp).digest("hex");
            if (hashedOtp === d.hashedOtp) validDocRef = doc.ref;
          } else if (resetToken && d.token === resetToken) {
            validDocRef = doc.ref;
          } else if (d.verified === true) {
            validDocRef = doc.ref;
          }
        }
      });
    }

    // 3. UID query fallback
    if (!validDocRef) {
      const uidSnapshot = await admin.firestore().collection("password_resets")
        .where("uid", "==", userRecord.uid)
        .where("used", "==", false)
        .get();

      uidSnapshot.forEach((doc) => {
        const d = doc.data();
        const expiresAt = d.expiresAt ? (d.expiresAt.toMillis ? d.expiresAt.toMillis() : new Date(d.expiresAt).getTime()) : 0;
        if (expiresAt > Date.now()) {
          if (otp) {
            const hashedOtp = crypto.createHash("sha256").update(otp).digest("hex");
            if (hashedOtp === d.hashedOtp) validDocRef = doc.ref;
          } else if (d.verified === true) {
            validDocRef = doc.ref;
          }
        }
      });
    }

    if (!validDocRef) {
      throw new functions.https.HttpsError("invalid-argument", "Invalid, expired, or unverified password reset session. Please request a new OTP.");
    }

    // Update password directly in Firebase Auth
    await admin.auth().updateUser(userRecord.uid, { password: newPassword });
    await validDocRef.update({
      used: true,
      completedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    console.log(`[Cloud Function] Password reset completed successfully for ${identifier} (${userRecord.uid})`);
    return { success: true, message: "Password updated successfully." };
  } catch (error) {
    console.error("verifyOtpAndResetPassword error:", error);
    if (error instanceof functions.https.HttpsError) throw error;
    throw new functions.https.HttpsError("internal", error.message || "Failed to reset password.");
  }
});

exports.completePasswordReset = exports.verifyOtpAndResetPassword;

