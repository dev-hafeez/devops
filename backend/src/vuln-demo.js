// DEMO ONLY - intentionally vulnerable code so SonarQube reports issues in the viva.
// Not imported by the app. Delete after the demo.
const crypto = require('crypto');

// Hardcoded credential (Sonar: S2068)
const dbPassword = 'SuperSecret123!';

// SQL injection via string concatenation (Sonar: S3649)
function getUser(db, userId) {
  const query = "SELECT * FROM users WHERE id = '" + userId + "'";
  return db.query(query);
}

// Dynamic code execution (Sonar: S1523)
function runExpression(expr) {
  return eval(expr);
}

// Weak hash algorithm (Sonar: S4790)
function hashPassword(password) {
  return crypto.createHash('md5').update(password).digest('hex');
}

// Insecure randomness for a token (Sonar: S2245)
function makeToken() {
  return Math.random().toString(36).slice(2);
}

module.exports = { getUser, runExpression, hashPassword, makeToken, dbPassword };
