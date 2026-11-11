// ============================================================
//  scripts/check_firestore_resets.js
// ============================================================

const fs = require('fs');

async function checkFirestore() {
  const configFile = 'C:/Users/kzari/.config/configstore/firebase-tools.json';
  const data = JSON.parse(fs.readFileSync(configFile, 'utf8'));
  const accessToken = data.tokens.access_token;

  const res = await fetch('https://firestore.googleapis.com/v1/projects/zaripro-a7d6a/databases/(default)/documents/password_resets', {
    method: 'GET',
    headers: {
      'Authorization': 'Bearer ' + accessToken,
    },
  });

  const json = await res.json();
  console.log('Password Resets collection:', JSON.stringify(json, null, 2));
}

checkFirestore().catch(console.error);
