'use strict';

/**
 * `requireAuth`: accepts `Authorization: Bearer <accessToken>`, verifies the
 * JWT and loads the user's current role and status from the database.
 * Sets `req.user = { id, role }`.
 *
 * 401 UNAUTHORIZED    no or malformed header, or the account no longer exists
 * 401 TOKEN_EXPIRED   token was valid but has expired (client should refresh)
 * 401 INVALID_TOKEN   bad signature, wrong issuer/audience, wrong algorithm
 * 403 ACCOUNT_SUSPENDED
 */
const { TokenExpiredError } = require('jsonwebtoken');
const ApiError = require('../utils/ApiError');
const asyncHandler = require('../utils/asyncHandler');
const { verifyAccessToken } = require('../utils/tokens');
const usersRepo = require('../modules/users/repo');

const BEARER = /^Bearer\s+(\S+)$/i;

/** Returns `{ userId }` or throws an ApiError. Also used by the socket handshake later. */
function authenticateToken(token) {
  try {
    return verifyAccessToken(token);
  } catch (err) {
    if (err instanceof TokenExpiredError) {
      throw ApiError.unauthorized('Your session has expired', 'TOKEN_EXPIRED');
    }
    throw ApiError.unauthorized('Invalid access token', 'INVALID_TOKEN');
  }
}

async function loadActiveUser(userId) {
  const user = await usersRepo.findAuthStateById(userId);
  if (!user || user.status === 'DELETED') {
    throw ApiError.unauthorized('Account not found');
  }
  if (user.status === 'SUSPENDED') {
    throw ApiError.forbidden('This account is suspended', 'ACCOUNT_SUSPENDED');
  }
  await usersRepo.touchLastActive(user.id);
  return { id: user.id, role: user.role };
}

const requireAuth = asyncHandler(async (req, res, next) => {
  const match = BEARER.exec(req.get('authorization') || '');
  if (!match) throw ApiError.unauthorized();
  const { userId } = authenticateToken(match[1]);
  req.user = await loadActiveUser(userId);
  next();
});

module.exports = { requireAuth, authenticateToken, loadActiveUser };
