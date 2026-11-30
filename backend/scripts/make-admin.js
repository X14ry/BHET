'use strict';

/**
 * `npm run make-admin -- someone@example.com`  (add `--revoke` to remove the role)
 *
 * Gives an existing account the ADMIN (moderator) role. There is deliberately
 * no API for this: only someone with database access can create moderators.
 */
const { env } = require('../src/config/env');
const { pool, closePool } = require('../src/config/db');
const { describeDbError } = require('../src/utils/dbErrors');

async function main() {
  const args = process.argv.slice(2);
  const revoke = args.includes('--revoke');
  const email = args
    .find((arg) => !arg.startsWith('--'))
    ?.trim()
    .toLowerCase();
  if (!email) {
    console.error('Usage: npm run make-admin -- <email> [--revoke]');
    process.exitCode = 1;
    return;
  }
  const role = revoke ? 'USER' : 'ADMIN';
  const [result] = await pool.query('UPDATE users SET role = ? WHERE email = ?', [role, email]);
  if (result.affectedRows === 0) {
    console.error(`No account with email ${email}. Register it first.`);
    process.exitCode = 1;
    return;
  }
  console.log(`${email} is now ${role}. It applies on the next request (no re-login needed).`);
}

main()
  .catch((err) => {
    console.error(`make-admin failed: ${describeDbError(err, env)}`);
    process.exitCode = 1;
  })
  .finally(() => closePool());
