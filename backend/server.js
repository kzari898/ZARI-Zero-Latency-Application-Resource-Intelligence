const express = require("express");
const cors = require("cors");
const admin = require("firebase-admin");
const nodemailer = require("nodemailer");
const crypto = require("crypto");
const fs = require("fs");
const path = require("path");

const app = express();
app.use(cors());
app.use(express.json());

// 1. Load Service Account Key
const serviceAccountPath = path.join(__dirname, "serviceAccountKey.json");

if (!fs.existsSync(serviceAccountPath)) {
  console.error("❌ ERROR: serviceAccountKey.json not found!");
  console.error("Please download it from Firebase Console -> Project Settings -> Service Accounts");
  console.error("And place it in the 'backend' folder.");
  process.exit(1);
}

const serviceAccount = require(serviceAccountPath);

admin.initializeApp({
  credential: admin.credential.cert(serviceAccount)
});

// 2. Configure Nodemailer (Optional for FYP)
// Set your SMTP details here if you want real emails.
const transporter = nodemailer.createTransport({
  service: "gmail",
  auth: {
    user: process.env.SMTP_EMAIL || "your-email@gmail.com",
    pass: process.env.SMTP_PASS || "your-app-password",
  },
});

const otps = new Map();

function generateOTP() {
  return "123456"; // Hardcoded for FYP demo
}

// ==========================================
// ROUTE: POST /sendOtp
// ==========================================
app.post("/sendOtp", async (req, res) => {
  const { identifier } = req.body;

  if (!identifier || typeof identifier !== "string") {
    return res.status(400).json({ error: "Valid email or phone number is required." });
  }

  const isEmail = identifier.includes('@');

  try {
    // 1. Verify user exists
    let userRecord;
    try {
      if (isEmail) {
        userRecord = await admin.auth().getUserByEmail(identifier);
      } else {
        userRecord = await admin.auth().getUserByPhoneNumber(identifier);
      }
    } catch (e) {
      if (e.code === 'auth/user-not-found') {
        return res.json({ success: true, message: "If your account is registered, an OTP will be sent." });
      }
      throw e;
    }

    // 2. Rate limiting check (using Map for FYP)
    const existing = otps.get(userRecord.uid);
    if (existing && existing.createdAt > Date.now() - 60000) {
      return res.status(429).json({ error: "Please wait 60 seconds before requesting another OTP." });
    }

    // 3. Generate OTP & Hash
    const plainOtp = generateOTP();
    const hashedOtp = crypto.createHash("sha256").update(plainOtp).digest("hex");
    const expiresAt = Date.now() + 10 * 60000;

    // 4. Store in memory (instead of Firestore)
    otps.set(userRecord.uid, {
      identifier: identifier,
      hashedOtp: hashedOtp,
      createdAt: Date.now(),
      expiresAt: expiresAt,
      used: false
    });

    // 5. Send Email or SMS
    if (isEmail) {
      const mailOptions = {
        from: `"ZARI Security" <noreply@zari.app>`,
        to: identifier,
        subject: "ZARI - Your Password Reset OTP",
        text: `Your OTP for password reset is: ${plainOtp}. It will expire in 10 minutes.`,
        html: `
          <div style="font-family: Arial, sans-serif; padding: 20px; color: #333;">
            <h2>ZARI Password Reset</h2>
            <p>Your 6-digit OTP is:</p>
            <h1 style="letter-spacing: 5px; color: #8A2BE2;">${plainOtp}</h1>
            <p>This code expires in 10 minutes.</p>
          </div>
        `
      };

      try {
        await transporter.sendMail(mailOptions);
        console.log(`[EMAIL] OTP sent to ${identifier}`);
      } catch (err) {
        console.warn("[WARNING] SMTP Failed. Did you set up the email/password? OTP: ", plainOtp);
      }
    } else {
      console.log(`[MOCK SMS] Sending OTP ${plainOtp} to phone number ${identifier}`);
    }

    return res.json({ success: true, message: "OTP sent successfully." });
  } catch (error) {
    console.error("sendOtp error:", error);
    return res.status(500).json({ error: "Failed to send OTP." });
  }
});

// ==========================================
// ROUTE: POST /verifyOtpAndResetPassword
// ==========================================
app.post("/verifyOtpAndResetPassword", async (req, res) => {
  const { identifier, otp, newPassword } = req.body;

  if (!identifier || !otp || !newPassword || newPassword.length < 6) {
    return res.status(400).json({ error: "Identifier, OTP, and a new password (min 6 chars) are required." });
  }

  const isEmail = identifier.includes('@');

  try {
    let userRecord;
    try {
      if (isEmail) {
        userRecord = await admin.auth().getUserByEmail(identifier);
      } else {
        userRecord = await admin.auth().getUserByPhoneNumber(identifier);
      }
    } catch (e) {
      return res.status(400).json({ error: "Invalid or expired OTP." });
    }
    
    const hashedOtp = crypto.createHash("sha256").update(otp).digest("hex");

    // 1. Find valid OTP
    const validDoc = otps.get(userRecord.uid);

    if (!validDoc || validDoc.used) {
      return res.status(400).json({ error: "Invalid or expired OTP." });
    }

    if (validDoc.hashedOtp !== hashedOtp) {
      return res.status(400).json({ error: "Invalid or expired OTP." });
    }

    if (validDoc.expiresAt < Date.now()) {
      return res.status(400).json({ error: "OTP has expired." });
    }

    // 2. Update Password
    await admin.auth().updateUser(userRecord.uid, {
      password: newPassword
    });

    // 3. Mark OTP as used (or delete it)
    otps.delete(userRecord.uid);

    console.log(`[SUCCESS] Password reset for ${identifier}`);
    return res.json({ success: true, message: "Password updated successfully." });
  } catch (error) {
    console.error("verifyOtpAndResetPassword error:", error);
    return res.status(500).json({ error: "Failed to reset password." });
  }
});

// ==========================================
// START SERVER
// ==========================================
const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`🚀 ZARI Backend running on http://localhost:${PORT}`);
  console.log(`✅ Waiting for requests...`);
});
