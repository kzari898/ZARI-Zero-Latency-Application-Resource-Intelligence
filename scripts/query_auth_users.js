// ============================================================
//  scripts/query_auth_users.js
// ============================================================

const fs = require('fs');

async function checkAuthUsers() {
  const configFile = 'C:/Users/kzari/.config/configstore/firebase-tools.json';
  const data = JSON.parse(fs.readFileSync(configFile, 'utf8'));
  const accessToken = data.tokens.access_token;

  const res = await fetch('https://identitytoolkit.googleapis.com/v1/projects/zari-9f575/accounts:batchGet?maxResults=50', {
    method: 'GET',
    headers: {
      'Authorization': 'Bearer ' + accessToken,
    },
  });

  const json = await res.json();
  console.log('Users in zari-9f575:');
  if (json.users) {
    json.users.forEach(u => {
      console.log(`- UID: ${u.localId}, Email: ${u.email}, EmailVerified: ${u.emailVerified}`);
    });
  } else {
    console.log('No users found or response:', json);
  }
}

checkAuthUsers().catch(console.error);
