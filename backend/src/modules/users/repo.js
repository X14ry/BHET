'use strict';

/**
 * Data access for `users`. Every function takes an optional `db` (the pool or a
 * transaction connection) as its last argument.
 */
const { pool } = require('../../config/db');

const USER_COLUMNS = `
  u.id, u.email, u.password_hash, u.role, u.status, u.email_verified,
  u.date_of_birth, u.last_active_at, u.created_at,
  COALESCE(p.profile_complete, 0) AS profile_complete`;

async function findByEmail(email, db = pool) {
  const [rows] = await db.query(
    `SELECT ${USER_COLUMNS} FROM users u LEFT JOIN profiles p ON p.user_id = u.id WHERE u.email = ?`,
    [email],
  );
  return rows[0] || null;
}

async function findById(id, db = pool, { forUpdate = false } = {}) {
  const [rows] = await db.query(
    `SELECT ${USER_COLUMNS} FROM users u LEFT JOIN profiles p ON p.user_id = u.id WHERE u.id = ?` +
      (forUpdate ? ' FOR UPDATE' : ''),
    [id],
  );
  return rows[0] || null;
}

/** Minimal row used by the auth middleware on every request. */
async function findAuthStateById(id, db = pool) {
  const [rows] = await db.query('SELECT id, role, status FROM users WHERE id = ?', [id]);
  return rows[0] || null;
}

async function create({ email, passwordHash, dateOfBirth }, db = pool) {
  const [result] = await db.query(
    'INSERT INTO users (email, password_hash, date_of_birth) VALUES (?, ?, ?)',
    [email, passwordHash, dateOfBirth],
  );
  return result.insertId;
}

async function markEmailVerified(id, db = pool) {
  await db.query('UPDATE users SET email_verified = 1 WHERE id = ?', [id]);
}

async function updatePasswordHash(id, passwordHash, db = pool) {
  await db.query('UPDATE users SET password_hash = ? WHERE id = ?', [passwordHash, id]);
}

/** Updates last_active_at at most once every 5 minutes to keep writes cheap. */
async function touchLastActive(id, db = pool) {
  await db.query(
    `UPDATE users SET last_active_at = CURRENT_TIMESTAMP(3)
     WHERE id = ? AND (last_active_at IS NULL OR last_active_at < CURRENT_TIMESTAMP(3) - INTERVAL 5 MINUTE)`,
    [id],
  );
}

module.exports = {
  findByEmail,
  findById,
  findAuthStateById,
  create,
  markEmailVerified,
  updatePasswordHash,
  touchLastActive,
};
