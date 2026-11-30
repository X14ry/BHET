'use strict';

/**
 * Data access for `refresh_tokens` and `otp_codes`. Only hashes are stored.
 * Expiry is compared with the database clock (UTC) so the app server and
 * MySQL can't disagree about time.
 */
const { pool } = require('../../config/db');

// ---------- refresh tokens ----------

async function insertRefreshToken({ userId, tokenHash, ttlDays, userAgent }, db = pool) {
  await db.query(
    `INSERT INTO refresh_tokens (user_id, token_hash, expires_at, user_agent)
     VALUES (?, ?, CURRENT_TIMESTAMP(3) + INTERVAL ? DAY, ?)`,
    [userId, tokenHash, ttlDays, userAgent],
  );
}

/** Locks the row so two concurrent refreshes with the same token are serialised. */
async function findRefreshTokenForUpdate(tokenHash, db) {
  const [rows] = await db.query(
    `SELECT id, user_id, revoked_at, rotated_at, expires_at <= CURRENT_TIMESTAMP(3) AS expired
     FROM refresh_tokens WHERE token_hash = ? FOR UPDATE`,
    [tokenHash],
  );
  return rows[0] || null;
}

/** Retires a token because it was exchanged for a new one (see migration 003). */
async function markRefreshTokenRotated(id, db = pool) {
  await db.query(
    `UPDATE refresh_tokens SET revoked_at = CURRENT_TIMESTAMP(3), rotated_at = CURRENT_TIMESTAMP(3)
     WHERE id = ? AND revoked_at IS NULL`,
    [id],
  );
}

async function revokeRefreshTokenById(id, db = pool) {
  await db.query(
    'UPDATE refresh_tokens SET revoked_at = CURRENT_TIMESTAMP(3) WHERE id = ? AND revoked_at IS NULL',
    [id],
  );
}

async function revokeRefreshTokenByHash(tokenHash, db = pool) {
  await db.query(
    'UPDATE refresh_tokens SET revoked_at = CURRENT_TIMESTAMP(3) WHERE token_hash = ? AND revoked_at IS NULL',
    [tokenHash],
  );
}

async function revokeAllRefreshTokens(userId, db = pool) {
  await db.query(
    'UPDATE refresh_tokens SET revoked_at = CURRENT_TIMESTAMP(3) WHERE user_id = ? AND revoked_at IS NULL',
    [userId],
  );
}

/** Housekeeping: expired tokens can never be used again, so drop them. */
async function deleteExpiredRefreshTokens(userId, db = pool) {
  await db.query(
    'DELETE FROM refresh_tokens WHERE user_id = ? AND expires_at < CURRENT_TIMESTAMP(3)',
    [userId],
  );
}

// ---------- one-time codes ----------

/** The newest usable code for this user and purpose, with a cooldown flag. */
async function findActiveOtp(userId, purpose, cooldownSeconds, db = pool) {
  const [rows] = await db.query(
    `SELECT id, created_at > CURRENT_TIMESTAMP(3) - INTERVAL ? SECOND AS in_cooldown
     FROM otp_codes
     WHERE user_id = ? AND purpose = ? AND consumed_at IS NULL AND expires_at > CURRENT_TIMESTAMP(3)
     ORDER BY id DESC LIMIT 1`,
    [cooldownSeconds, userId, purpose],
  );
  return rows[0] || null;
}

/** Locked variant used when checking a code. */
async function findActiveOtpForUpdate(userId, purpose, db) {
  const [rows] = await db.query(
    `SELECT id, code_hash, attempts FROM otp_codes
     WHERE user_id = ? AND purpose = ? AND consumed_at IS NULL AND expires_at > CURRENT_TIMESTAMP(3)
     ORDER BY id DESC LIMIT 1 FOR UPDATE`,
    [userId, purpose],
  );
  return rows[0] || null;
}

/** Retires every unused code for this purpose (consumed_at doubles as "no longer valid"). */
async function invalidateOtps(userId, purpose, db = pool) {
  await db.query(
    `UPDATE otp_codes SET consumed_at = CURRENT_TIMESTAMP(3)
     WHERE user_id = ? AND purpose = ? AND consumed_at IS NULL`,
    [userId, purpose],
  );
}

async function deleteStaleOtps(userId, db = pool) {
  await db.query(
    'DELETE FROM otp_codes WHERE user_id = ? AND (expires_at < CURRENT_TIMESTAMP(3) OR consumed_at IS NOT NULL)',
    [userId],
  );
}

async function insertOtp({ userId, purpose, codeHash, ttlMinutes }, db = pool) {
  await db.query(
    `INSERT INTO otp_codes (user_id, purpose, code_hash, expires_at)
     VALUES (?, ?, ?, CURRENT_TIMESTAMP(3) + INTERVAL ? MINUTE)`,
    [userId, purpose, codeHash, ttlMinutes],
  );
}

async function incrementOtpAttempts(id, db = pool) {
  await db.query('UPDATE otp_codes SET attempts = attempts + 1 WHERE id = ?', [id]);
}

async function consumeOtp(id, db = pool) {
  await db.query('UPDATE otp_codes SET consumed_at = CURRENT_TIMESTAMP(3) WHERE id = ?', [id]);
}

module.exports = {
  insertRefreshToken,
  findRefreshTokenForUpdate,
  markRefreshTokenRotated,
  revokeRefreshTokenById,
  revokeRefreshTokenByHash,
  revokeAllRefreshTokens,
  deleteExpiredRefreshTokens,
  findActiveOtp,
  findActiveOtpForUpdate,
  invalidateOtps,
  deleteStaleOtps,
  insertOtp,
  incrementOtpAttempts,
  consumeOtp,
};
