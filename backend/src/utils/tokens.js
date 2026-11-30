'use strict';

/**
 * Access and refresh tokens.
 *
 * - Access token: short-lived JWT (HS256, ACCESS_TTL, default 15 min). Its
 *   subject is the user id. Role and status are re-read from the database on
 *   every request, so a suspension takes effect immediately.
 * - Refresh token: an opaque random string (256 bits), valid for
 *   REFRESH_TTL_DAYS. Only an HMAC-SHA256 of it (keyed with JWT_REFRESH_SECRET)
 *   is stored, so a database leak does not reveal usable tokens.
 */
const crypto = require('crypto');
const jwt = require('jsonwebtoken');
const { env } = require('../config/env');

const ISSUER = 'bhet-api';
const AUDIENCE = 'bhet-app';
const ALGORITHM = 'HS256';

function signAccessToken(userId) {
  return jwt.sign({}, env.JWT_ACCESS_SECRET, {
    algorithm: ALGORITHM,
    subject: String(userId),
    expiresIn: env.ACCESS_TTL,
    issuer: ISSUER,
    audience: AUDIENCE,
  });
}

/**
 * Returns `{ userId }` for a valid access token. Throws jsonwebtoken's
 * `TokenExpiredError` or `JsonWebTokenError` otherwise.
 */
function verifyAccessToken(token) {
  const claims = jwt.verify(token, env.JWT_ACCESS_SECRET, {
    algorithms: [ALGORITHM],
    issuer: ISSUER,
    audience: AUDIENCE,
  });
  const userId = Number(claims.sub);
  if (!Number.isSafeInteger(userId) || userId <= 0) {
    throw new jwt.JsonWebTokenError('invalid subject');
  }
  return { userId };
}

function createRefreshToken() {
  return crypto.randomBytes(32).toString('base64url');
}

function hashRefreshToken(token) {
  return crypto
    .createHmac('sha256', env.JWT_REFRESH_SECRET)
    .update(`refresh:${token}`)
    .digest('hex');
}

module.exports = {
  ISSUER,
  AUDIENCE,
  signAccessToken,
  verifyAccessToken,
  createRefreshToken,
  hashRefreshToken,
};
