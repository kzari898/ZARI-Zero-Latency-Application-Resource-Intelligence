const express = require("express");
const cors = require("cors");
const admin = require("firebase-admin");
const nodemailer = require("nodemailer");
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");

try {
  require("dotenv").config();
} catch (_) {
  // dotenv optional in production if passed via process.env
}

const app = express();
app.use(cors());
app.use(express.json());

// 1. Load Service Account Key
const serviceAccountPath = path.join(__dirname, "serviceAccountKey.json");

if (!fs.existsSync(serviceAccountPath)) {
  console.error("❌ ERROR: serviceAccountKey.json not found!");
  process.exit(1);
}

const serviceAccount = require(serviceAccountPath);

if (!admin.apps.length) {
  admin.initializeApp({
    credential: admin.credential.cert(serviceAccount)
  });
}

const db = admin.firestore();

// 2. SMTP Transporter Configuration
const SMTP_EMAIL = process.env.SMTP_EMAIL || "kzari898@gmail.com";
const SMTP_PASS = process.env.SMTP_PASS || "ylwz sqrs ygsi aulh";

const transporter = nodemailer.createTransport({
  service: "gmail",
  auth: {
    user: SMTP_EMAIL,
    pass: SMTP_PASS,
  },
});

function generateSecureOTP() {
  return Math.floor(100000 + Math.random() * 900000).toString();
}

function hashString(str) {
  return crypto.createHash("sha256").update(str).digest("hex");
}

function emailToDocId(email) {
  return email.trim().toLowerCase().replace(/[^a-zA-Z0-9_]/g, "_");
}

// ==========================================
// ROUTE: POST /sendOtp
// ==========================================
app.post("/sendOtp", async (req, res) => {
  const { identifier } = req.body;

  if (!identifier || typeof identifier !== "string" || !identifier.includes("@")) {
    return res.status(400).json({ error: "Valid email address is required." });
  }

  const sanitizedEmail = identifier.trim().toLowerCase();

  try {
    // 1. Verify user exists in Firebase Auth
    let userRecord;
    try {
      userRecord = await admin.auth().getUserByEmail(sanitizedEmail);
    } catch (e) {
      if (e.code === "auth/user-not-found") {
        return res.status(404).json({ error: "No account found with this email address." });
      }
      throw e;
    }

    // 2. Rate limiting check (60 seconds)
    const docId = emailToDocId(sanitizedEmail);
    const resetDocRef = db.collection("password_resets").doc(docId);
    const existingDoc = await resetDocRef.get();

    if (existingDoc.exists) {
      const data = existingDoc.data();
      if (data && data.createdAt) {
        const lastCreated = data.createdAt.toDate ? data.createdAt.toDate().getTime() : data.createdAt;
        const elapsed = (Date.now() - lastCreated) / 1000;
        if (elapsed < 60) {
          const waitSec = Math.ceil(60 - elapsed);
          return res.status(429).json({ error: `Please wait ${waitSec} seconds before requesting another OTP.` });
        }
      }
    }

    // 3. Generate 6-digit OTP & Hash
    const plainOtp = generateSecureOTP();
    const hashedOtp = hashString(plainOtp);
    const expiresAt = new Date(Date.now() + 10 * 60 * 1000); // 10 minutes

    // 4. Save to Firestore
    await resetDocRef.set({
      email: sanitizedEmail,
      uid: userRecord.uid,
      hashedOtp: hashedOtp,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      expiresAt: admin.firestore.Timestamp.fromDate(expiresAt),
      attempts: 0,
      used: false
    });

    // 5. Send High-Tech Z.A.R.I. OTP Email
    const mailOptions = {
      from: `"Z.A.R.I. Security" <${SMTP_EMAIL}>`,
      to: sanitizedEmail,
      subject: `⚡ Z.A.R.I. Password Reset Code: ${plainOtp}`,
      html: `
        <!DOCTYPE html>
        <html>
        <head>
          <meta charset="utf-8">
          <title>Z.A.R.I. Password Reset Code</title>
        </head>
        <body style="margin: 0; padding: 0; background-color: #06070F; font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; color: #E2E8F0;">
          <table border="0" cellpadding="0" cellspacing="0" width="100%" style="background-color: #06070F; padding: 40px 10px;">
            <tr>
              <td align="center">
                <table border="0" cellpadding="0" cellspacing="0" width="100%" style="max-width: 520px; background: linear-gradient(145deg, #111322, #0D0E1A); border: 1px solid rgba(0, 240, 255, 0.25); border-radius: 16px; overflow: hidden; box-shadow: 0 10px 40px rgba(0, 0, 0, 0.8);">
                  <tr>
                    <td height="4" style="background: linear-gradient(90deg, #00F0FF, #7000FF, #00F0FF);"></td>
                  </tr>
                  <tr>
                    <td style="padding: 40px 32px; text-align: center;">
                      <h1 style="margin: 0 0 8px 0; font-size: 24px; font-weight: 800; letter-spacing: 4px; color: #FFFFFF; text-transform: uppercase;">
                        Z.A.R.I.
                      </h1>
                      <p style="margin: 0 0 24px 0; font-size: 11px; letter-spacing: 2px; color: #00F0FF; text-transform: uppercase; font-family: monospace;">
                        Zero-Latency Application Resource Intelligence
                      </p>
                      <div style="height: 1px; background: rgba(255, 255, 255, 0.08); margin: 20px 0 28px 0;"></div>
                      <h2 style="margin: 0 0 12px 0; font-size: 17px; color: #FFFFFF; font-weight: 600;">
                        Password Reset Verification Code
                      </h2>
                      <p style="margin: 0 0 28px 0; font-size: 13px; line-height: 1.6; color: #94A3B8;">
                        We received a request to reset the password for <strong>${sanitizedEmail}</strong>. Use the 6-digit code below:
                      </p>
                      <div style="background: rgba(0, 240, 255, 0.06); border: 1px dashed #00F0FF; border-radius: 12px; padding: 20px; margin: 24px 0;">
                        <span style="font-size: 38px; font-weight: 900; letter-spacing: 12px; color: #00F0FF; font-family: monospace; display: inline-block; margin-left: 12px;">
                          ${plainOtp}
                        </span>
                      </div>
                      <p style="margin: 0 0 20px 0; font-size: 12px; color: #64748B;">
                        ⏱️ This code expires in <strong>10 minutes</strong>. Do not share this code.
                      </p>
                    </td>
                  </tr>
                  <tr>
                    <td style="background-color: #080912; padding: 16px; text-align: center; border-top: 1px solid rgba(255, 255, 255, 0.05);">
                      <p style="margin: 0; font-size: 10px; color: #475569; letter-spacing: 1px; font-family: monospace;">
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
      `
    };

    await transporter.sendMail(mailOptions);
    console.log(`[SUCCESS] 6-digit OTP email sent to ${sanitizedEmail}`);

    return res.json({ success: true, message: "Verification OTP code sent to your email." });
  } catch (error) {
    console.error("sendOtp error:", error);
    return res.status(500).json({ error: "Failed to send OTP email: " + (error.message || error) });
  }
});

// ==========================================
// ROUTE: POST /verifyOtpAndResetPassword
// ==========================================
app.post("/verifyOtpAndResetPassword", async (req, res) => {
  const { identifier, otp, token, newPassword } = req.body;

  if (!identifier || !newPassword || newPassword.length < 6) {
    return res.status(400).json({ error: "Email and a new password (min 6 characters) are required." });
  }

  const sanitizedEmail = identifier.trim().toLowerCase();

  try {
    // 1. Fetch user from Firebase Auth
    let userRecord;
    try {
      userRecord = await admin.auth().getUserByEmail(sanitizedEmail);
    } catch (e) {
      return res.status(404).json({ error: "User account not found." });
    }

    // 2. Validate OTP / Token from Firestore
    const docId = emailToDocId(sanitizedEmail);
    const resetDocRef = db.collection("password_resets").doc(docId);
    const docSnapshot = await resetDocRef.get();

    if (!docSnapshot.exists) {
      return res.status(400).json({ error: "No active OTP request found. Please request a new OTP code." });
    }

    const data = docSnapshot.data();
    if (data.used) {
      return res.status(400).json({ error: "This OTP code has already been used. Please request a new one." });
    }

    const expiresAt = data.expiresAt ? (data.expiresAt.toDate ? data.expiresAt.toDate() : new Date(data.expiresAt)) : new Date(0);
    if (new Date() > expiresAt) {
      return res.status(400).json({ error: "This OTP code has expired. Please request a new one." });
    }

    if ((data.attempts || 0) >= 5) {
      return res.status(429).json({ error: "Too many incorrect attempts. Please request a new OTP." });
    }

    if (otp) {
      const inputOtp = otp.toString().trim();
      const hashedInput = hashString(inputOtp);
      if (hashedInput !== data.hashedOtp) {
        await resetDocRef.update({ attempts: (data.attempts || 0) + 1 });
        return res.status(400).json({ error: "Incorrect OTP code. Please check and try again." });
      }
    } else if (token) {
      if (token !== data.token && !data.verified) {
        return res.status(400).json({ error: "Invalid session token. Please re-verify OTP." });
      }
    } else if (!data.verified) {
      return res.status(400).json({ error: "OTP verification required before reset." });
    }

    // 3. Update password directly in Firebase Auth
    await admin.auth().updateUser(userRecord.uid, {
      password: newPassword,
    });

    // 4. Mark OTP as used
    await resetDocRef.update({ used: true });

    // 5. Send Security Alert Email
    try {
      const alertOptions = {
        from: `"Z.A.R.I. Security" <${SMTP_EMAIL}>`,
        to: sanitizedEmail,
        subject: "🛡️ Security Alert: Z.A.R.I. Password Successfully Changed",
        html: `
          <div style="font-family: Arial, sans-serif; background-color: #06070F; color: #E2E8F0; padding: 30px; border-radius: 12px;">
            <h2 style="color: #00FF88;">🛡️ Password Successfully Changed</h2>
            <p>The password for your Z.A.R.I. account (<strong>${sanitizedEmail}</strong>) was successfully reset.</p>
            <p style="color: #94A3B8; font-size: 12px;">Time: ${new Date().toUTCString()}</p>
            <p style="color: #64748B; font-size: 11px;">If you made this change, you are all set! You can now sign in with your new password.</p>
          </div>
        `
      };
      await transporter.sendMail(alertOptions);
    } catch (e) {
      console.warn("Security alert send warning:", e);
    }

    console.log(`[SUCCESS] Password updated in Firebase Auth for ${sanitizedEmail}`);
    return res.json({ success: true, message: "Password updated successfully in Firebase Auth!" });
  } catch (error) {
    console.error("verifyOtpAndResetPassword error:", error);
    return res.status(500).json({ error: "Failed to reset password: " + (error.message || error) });
  }
});

// ==========================================
// START SERVER
// ==========================================
const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`🚀 ZARI Backend running on http://localhost:${PORT}`);
  console.log(`✅ Ready to handle OTP & Password Resets directly!`);
});
