// ============================================================
//  scripts/send_reset.js
//  Direct Firebase Auth Password Reset Link Generator & SMTP Dispatcher
// ============================================================

const fs = require('fs');
const path = require('path');
const nodemailer = require('../functions/node_modules/nodemailer');

async function sendOfficialResetEmail(targetEmail) {
  const recipient = targetEmail || 'kzari898@gmail.com';
  console.log(`[ZARI Reset Generator] Generating official Firebase Auth reset link for: ${recipient}...`);

  const tokenData = JSON.parse(
    fs.readFileSync('C:/Users/kzari/.config/configstore/firebase-tools.json', 'utf8')
  ).tokens;

  // 1. Request official Firebase Auth oobCode
  const res = await fetch('https://identitytoolkit.googleapis.com/v1/projects/zaripro-a7d6a/accounts:sendOobCode', {
    method: 'POST',
    headers: {
      'Authorization': 'Bearer ' + tokenData.access_token,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      requestType: 'PASSWORD_RESET',
      email: recipient,
      returnOobLink: true,
    }),
  });

  const data = await res.json();
  if (!data.oobCode) {
    throw new Error('Failed to generate oobCode: ' + JSON.stringify(data));
  }

  const oobCode = data.oobCode;
  const webResetUrl = `https://zaripro-a7d6a.web.app/reset-password.html?email=${encodeURIComponent(recipient)}&oobCode=${encodeURIComponent(oobCode)}`;
  const directFirebaseUrl = data.oobLink;

  console.log(`[ZARI Reset Generator] oobCode generated successfully!`);
  console.log(`[ZARI Reset Generator] Interactive Web Portal URL: ${webResetUrl}`);
  console.log(`[ZARI Reset Generator] Direct Firebase Fallback URL: ${directFirebaseUrl}`);

  // 2. Dispatch via direct Gmail SMTP
  const transporter = nodemailer.createTransport({
    service: 'gmail',
    auth: {
      user: 'kzari898@gmail.com',
      pass: 'ylwz sqrs ygsi aulh',
    },
  });

  const mailOptions = {
    from: '"Z.A.R.I. Master Gate" <kzari898@gmail.com>',
    to: recipient,
    subject: '⚡ Z.A.R.I. Official Password Reset Link (Active & Ready)',
    html: `
      <!DOCTYPE html>
      <html>
      <head><meta charset="utf-8"></head>
      <body style="margin:0; padding:0; background-color:#06070F; font-family:'Segoe UI', Roboto, sans-serif; color:#E2E8F0;">
        <table border="0" cellpadding="0" cellspacing="0" width="100%" style="background-color:#06070F; padding:40px 10px;">
          <tr>
            <td align="center">
              <table border="0" cellpadding="0" cellspacing="0" width="100%" style="max-width:540px; background:#0D0E1A; border:1px solid rgba(0,240,255,0.4); border-radius:16px; overflow:hidden; box-shadow:0 20px 50px rgba(0,0,0,0.9);">
                <tr><td height="4" style="background:linear-gradient(90deg,#00F0FF,#7000FF,#00F0FF);"></td></tr>
                <tr>
                  <td style="padding:36px 32px; text-align:center;">
                    <div style="display:inline-block; background:linear-gradient(135deg,#00F0FF,#7000FF); padding:8px 16px; border-radius:8px; margin-bottom:16px;">
                      <span style="font-size:20px; font-weight:900; letter-spacing:4px; color:#06070F;">Z.A.R.I.</span>
                    </div>
                    <h1 style="margin:0 0 16px 0; font-size:20px; color:#FFF; font-weight:700;">Official Master Password Reset</h1>
                    
                    <div style="background:rgba(255,184,0,0.08); border:1px solid rgba(255,184,0,0.3); border-radius:10px; padding:14px 16px; margin:0 0 24px 0; text-align:left;">
                      <p style="margin:0; font-size:12px; line-height:1.5; color:#FFB800;">
                        ⚠️ <strong>MANDATORY:</strong> Please click the button below to update your password in Firebase Authentication. This will immediately allow you to sign in on the desktop application.
                      </p>
                    </div>

                    <!-- Interactive Web Reset Button -->
                    <table border="0" cellpadding="0" cellspacing="0" align="center" style="margin-bottom:24px;">
                      <tr>
                        <td align="center" style="border-radius:10px; background:linear-gradient(90deg,#00F0FF,#7000FF); box-shadow:0 4px 20px rgba(0,240,255,0.4);">
                          <a href="${webResetUrl}" target="_blank" style="display:inline-block; padding:16px 36px; font-size:14px; font-weight:800; letter-spacing:2px; color:#06070F; text-decoration:none; text-transform:uppercase;">
                            RESET PASSWORD NOW &rarr;
                          </a>
                        </td>
                      </tr>
                    </table>

                    <p style="margin:0 0 12px 0; font-size:12px; color:#94A3B8;">
                      If you prefer the standard Google page, click below:
                    </p>
                    <p style="margin:0 0 20px 0; font-size:11px; word-break:break-all;">
                      <a href="${directFirebaseUrl}" style="color:#00F0FF;">${directFirebaseUrl}</a>
                    </p>
                    
                    <p style="margin:0; font-size:11px; color:#64748B;">
                      ⏱️ This official Firebase token expires in 60 minutes &bull; Single-use only
                    </p>
                  </td>
                </tr>
              </table>
            </td>
          </tr>
        </table>
      </body>
      </html>
    `,
  };

  const info = await transporter.sendMail(mailOptions);
  console.log('[ZARI Reset Generator] Email dispatched successfully! Message ID:', info.messageId);
  return { webResetUrl, directFirebaseUrl };
}

const target = process.argv[2] || 'kzari898@gmail.com';
sendOfficialResetEmail(target)
  .then(res => {
    console.log('SUCCESS:', res);
    process.exit(0);
  })
  .catch(err => {
    console.error('ERROR:', err);
    process.exit(1);
  });
