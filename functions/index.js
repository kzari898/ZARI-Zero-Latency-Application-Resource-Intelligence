const functions = require("firebase-functions");
const admin = require("firebase-admin");
const nodemailer = require("nodemailer");
const crypto = require("crypto");

admin.initializeApp();

// Configure Nodemailer using Firebase Environment Variables
// To set this up locally or in production, run:
// firebase functions:config:set smtp.email="your-email@gmail.com" smtp.password="your-app-password"
const transporter = nodemailer.createTransport({
  service: "gmail",
  auth: {
    user: functions.config().smtp?.email || "mock-email@example.com",
    pass: functions.config().smtp?.password || "mock-password",
  },
});

/**
 * Helper to generate a 6 digit OTP
 */
function generateOTP() {
  return "123456"; // Hardcoded for FYP demo
}

/**
 * Callable Function: sendOtp
 * Generates an OTP, stores it in Firestore with expiration, and sends an email.
 */
exports.sendOtp = functions.https.onCall(async (data, context) => {
  const identifier = data.identifier;
  if (!identifier || typeof identifier !== "string") {
    throw new functions.https.HttpsError("invalid-argument", "Valid email or phone number is required.");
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
        return { success: true, message: "If your account is registered, an OTP will be sent." };
      }
      throw e;
    }

    // 2. Rate limiting check (simple check for recent OTP requests)
    const recentResets = await admin.firestore()
      .collection("password_resets")
      .where("uid", "==", userRecord.uid)
      .where("createdAt", ">", admin.firestore.Timestamp.fromMillis(Date.now() - 60000)) // 1 min cooldown
      .get();
      
    if (!recentResets.empty) {
      throw new functions.https.HttpsError("resource-exhausted", "Please wait 60 seconds before requesting another OTP.");
    }

    // 3. Generate OTP & Hash
    const plainOtp = generateOTP();
    const hashedOtp = crypto.createHash("sha256").update(plainOtp).digest("hex");
    const expiresAt = admin.firestore.Timestamp.fromMillis(Date.now() + 10 * 60000); // 10 minutes

    // 4. Store in Firestore securely
    await admin.firestore().collection("password_resets").add({
      uid: userRecord.uid,
      identifier: identifier,
      hashedOtp: hashedOtp,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      expiresAt: expiresAt,
      used: false
    });

    // 5. Send Email or SMS
    if (isEmail) {
      const mailOptions = {
        from: `"ZARI Security" <${functions.config().smtp?.email || "noreply@zari.app"}>`,
        to: identifier,
        subject: "ZARI - Your Password Reset OTP",
        text: `Your OTP for password reset is: ${plainOtp}. It will expire in 10 minutes. Do not share this code with anyone.`,
        html: `
          <div style="font-family: Arial, sans-serif; padding: 20px; color: #333;">
            <h2>ZARI Password Reset</h2>
            <p>You requested a password reset for your ZARI account.</p>
            <p>Your 6-digit OTP is:</p>
            <h1 style="letter-spacing: 5px; color: #8A2BE2;">${plainOtp}</h1>
            <p>This code expires in 10 minutes. If you did not request this, please ignore this message.</p>
          </div>
        `
      };

      if (functions.config().smtp?.email) {
        await transporter.sendMail(mailOptions);
      } else {
        console.warn("SMTP not configured. Generated OTP for email: ", plainOtp);
      }
    } else {
      // Mock SMS for FYP
      console.log(`[MOCK SMS] Sending OTP ${plainOtp} to phone number ${identifier}`);
    }

    return { success: true, message: "OTP sent successfully." };
  } catch (error) {
    console.error("sendOtp error:", error);
    throw new functions.https.HttpsError("internal", error.message || "Failed to send OTP.");
  }
});

/**
 * Callable Function: verifyOtpAndResetPassword
 * Verifies the OTP and securely updates the user's password.
 */
exports.verifyOtpAndResetPassword = functions.https.onCall(async (data, context) => {
  const identifier = data.identifier;
  const otp = data.otp;
  const newPassword = data.newPassword;

  if (!identifier || !otp || !newPassword || newPassword.length < 6) {
    throw new functions.https.HttpsError("invalid-argument", "Identifier, OTP, and a new password (min 6 chars) are required.");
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
      throw new functions.https.HttpsError("invalid-argument", "Invalid or expired OTP.");
    }
    const hashedOtp = crypto.createHash("sha256").update(otp).digest("hex");

    // 1. Find valid OTP
    const otpDocs = await admin.firestore().collection("password_resets")
      .where("uid", "==", userRecord.uid)
      .where("hashedOtp", "==", hashedOtp)
      .where("used", "==", false)
      .get();

    if (otpDocs.empty) {
      throw new functions.https.HttpsError("invalid-argument", "Invalid or expired OTP.");
    }

    let validDoc = null;
    let validDocId = null;

    otpDocs.forEach(doc => {
      const data = doc.data();
      if (data.expiresAt.toMillis() > Date.now()) {
        validDoc = data;
        validDocId = doc.id;
      }
    });

    if (!validDoc) {
      throw new functions.https.HttpsError("invalid-argument", "OTP has expired.");
    }

    // 2. Update Password
    await admin.auth().updateUser(userRecord.uid, {
      password: newPassword
    });

    // 3. Mark OTP as used
    await admin.firestore().collection("password_resets").doc(validDocId).update({
      used: true
    });

    return { success: true, message: "Password updated successfully." };
  } catch (error) {
    console.error("verifyOtpAndResetPassword error:", error);
    throw new functions.https.HttpsError("internal", error.message || "Failed to reset password.");
  }
});
