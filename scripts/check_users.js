// ============================================================
//  scripts/check_users.js
// ============================================================

const fs = require('fs');

async function checkUsers() {
  const configFile = 'C:/Users/kzari/.config/configstore/firebase-tools.json';
  const data = JSON.parse(fs.readFileSync(configFile, 'utf8'));
  const accessToken = data.tokens.access_token;

  console.log('[ZARI Diagnostic] Fetching registered users from Firebase Auth...');
  const res = await fetch('https://identitytoolkit.googleapis.com/v1/projects/zaripro-a7d6a/accounts:batchGet', {
    method: 'GET',
    headers: {
      'Authorization': 'Bearer ' + accessToken,
    },
  });

  // Alternative endpoint to query users
  const res2 = await fetch('https://identitytoolkit.googleapis.com/v1/projects/zaripro-a7d6a/accounts', {
    method: 'GET',
    headers: {
      'Authorization': 'Bearer ' + accessToken,
    },
  });

  console.log('Endpoint 1 status:', res.status);
  console.log('Endpoint 2 status:', res2.status);
  if (res2.ok) {
    const json2 = await res2.json();
    console.log('Users:', JSON.stringify(json2, null, 2));
  }
}

checkUsers().catch(console.error);
