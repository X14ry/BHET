'use strict';

/**
 * `npm run create-admin -- admin@bhet.local [--password <password>]`
 *
 * Creates a moderator-only account: role ADMIN, email already confirmed, and
 * no dating profile, so it never shows up in Discover. Its login opens only
 * the admin panel (the web panel at /admin, and in the app it goes straight
 * to the admin panel). Without --password a strong one is generated and
 * printed once.
 *
 * Run it again for an existing account to set a new password (all of that
 * account's sessions are ended). There is deliberately no API for this: only
 * someone with access to the server can create moderators.
 */
const crypto = require('crypto');
const bcrypt = require('bcrypt');
const { env } = require('../src/config/env');
const { closePool, withTransaction } = require('../src/config/db');
const { describeDbError } = require('../src/utils/dbErrors');

/** A fixed adult birthday: the column is required, and moderators are not on Discover. */
const ADMIN_DATE_OF_BIRTH = '1990-01-01';

function argValue(args, name) {
  const index = args.indexOf(name);
  return index === -1 ? undefined : args[index + 1];
}

/** 16 characters: letters, digits and a symbol (always at least one of each). */
function generatePassword() {
  const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
  const digits = '23456789';
  const pick = (set, n) =>
    Array.from({ length: n }, () => set[crypto.randomInt(set.length)]).join('');
  return `${pick(letters, 6)}-${pick(digits, 3)}-${pick(letters + digits, 5)}`;
}

function passwordProblem(password) {
  if (password.length < 8) return 'at least 8 characters';
  if (Buffer.byteLength(password, 'utf8') > 72) return 'at most 72 bytes';
  if (!/[A-Za-z]/.test(password) || !/\d/.test(password)) return 'a letter and a digit';
  return null;
}

async function main() {
  const args = process.argv.slice(2);
  const given = argValue(args, '--password');
  const email = args
    .filter((arg, i) => !arg.startsWith('--') && args[i - 1] !== '--password')[0]
    ?.trim()
    .toLowerCase();
  if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    console.error('Usage: npm run create-admin -- <email> [--password <password>]');
    process.exitCode = 1;
    return;
  }
  const password = given ?? generatePassword();
  const problem = passwordProblem(password);
  if (problem) {
    console.error(`The password needs ${problem}.`);
    process.exitCode = 1;
    return;
  }
  const hash = await bcrypt.hash(password, env.BCRYPT_COST);

  const created = await withTransaction(async (db) => {
    const [rows] = await db.query('SELECT id, status FROM users WHERE email = ? FOR UPDATE', [
      email,
    ]);
    if (rows[0]) {
      if (rows[0].status === 'DELETED') {
        throw new Error(`${email} belongs to a deleted account; use another email.`);
      }
      await db.query(
        `UPDATE users SET role = 'ADMIN', status = 'ACTIVE', email_verified = 1, password_hash = ?
         WHERE id = ?`,
        [hash, rows[0].id],
      );
      // A new password ends every existing session of this account.
      await db.query(
        'UPDATE refresh_tokens SET revoked_at = CURRENT_TIMESTAMP(3) WHERE user_id = ? AND revoked_at IS NULL',
        [rows[0].id],
      );
      return false;
    }
    await db.query(
      `INSERT INTO users (email, password_hash, date_of_birth, role, email_verified)
       VALUES (?, ?, ?, 'ADMIN', 1)`,
      [email, hash, ADMIN_DATE_OF_BIRTH],
    );
    return true;
  });

  console.log(created ? 'Moderator account created.' : 'Moderator account updated (new password).');
  console.log(`  Email:    ${email}`);
  console.log(given ? '  Password: (the one you gave)' : `  Password: ${password}`);
  console.log('  Opens:    the admin panel only (web: /admin/, app: straight to the admin panel)');
  if (!given) console.log('Save the password now: it is not stored anywhere in plain text.');
}

main()
  .catch((err) => {
    console.error(`create-admin failed: ${describeDbError(err, env)}`);
    process.exitCode = 1;
  })
  .finally(() => closePool());
