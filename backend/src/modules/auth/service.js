'use strict';

/**
 * Auth business rules: registration with the 18+ gate, email verification,
 * login, refresh-token rotation with reuse detection, logout, password reset
 * and password change.
 */
const bcrypt = require('bcrypt');
const { env } = require('../../config/env');
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { isAdult } = require('../../utils/age');
const otp = require('../../utils/otp');
const tokens = require('../../utils/tokens');
const usersRepo = require('../users/repo');
const { toAccountDto } = require('../users/service');
const repo = require('./repo');

const OTP_OUTCOME = Object.freeze({ OK: 'OK', INVALID: 'INVALID', LOCKED: 'LOCKED' });

const GENERIC_CODE_SENT =
  'If an account exists for this email, we have sent a 6-digit code. It is valid for 10 minutes.';

const invalidCredentials = () =>
  ApiError.unauthorized('Email or password is incorrect', 'INVALID_CREDENTIALS');
const invalidOtp = () => ApiError.badRequest('The code is incorrect or has expired', 'INVALID_OTP');
const lockedOtp = () =>
  ApiError.badRequest('Too many wrong attempts. Please request a new code.', 'OTP_LOCKED');
const invalidRefreshToken = () =>
  ApiError.unauthorized(
    'Your session is no longer valid. Please log in again.',
    'INVALID_REFRESH_TOKEN',
  );
const suspended = () => ApiError.forbidden('This account is suspended', 'ACCOUNT_SUSPENDED');

/**
 * Compared against when the email is unknown, so a missing account takes as
 * long to reject as a wrong password (no user enumeration by timing).
 */
let dummyHashPromise;
function dummyHash() {
  dummyHashPromise ??= bcrypt.hash('bhet-timing-equaliser-1', env.BCRYPT_COST);
  return dummyHashPromise;
}

function truncateUserAgent(userAgent) {
  return userAgent ? userAgent.slice(0, 255) : null;
}

/** Creates a refresh token row and returns a fresh token pair. Call inside a transaction. */
async function issueTokenPair(userId, userAgent, db) {
  const refreshToken = tokens.createRefreshToken();
  await repo.insertRefreshToken(
    {
      userId,
      tokenHash: tokens.hashRefreshToken(refreshToken),
      ttlDays: env.REFRESH_TTL_DAYS,
      userAgent: truncateUserAgent(userAgent),
    },
    db,
  );
  return { accessToken: tokens.signAccessToken(userId), refreshToken };
}

/**
 * Issues a new code unless one was sent less than 60 seconds ago. Issuing a
 * code retires every older code for the same purpose. Returns the plain code,
 * or null when the cooldown applied.
 */
async function issueOtp(userId, purpose, db) {
  const active = await repo.findActiveOtp(userId, purpose, otp.OTP_RESEND_COOLDOWN_SECONDS, db);
  if (active && active.in_cooldown) return null;
  const code = otp.generateOtpCode();
  await repo.deleteStaleOtps(userId, db);
  await repo.invalidateOtps(userId, purpose, db);
  await repo.insertOtp(
    {
      userId,
      purpose,
      codeHash: otp.hashOtp(userId, purpose, code),
      ttlMinutes: otp.OTP_TTL_MINUTES,
    },
    db,
  );
  return code;
}

/**
 * Checks a code inside the caller's transaction. A wrong guess increments the
 * attempt counter (the caller commits before throwing, so the count sticks).
 * A correct code is consumed, so it works only once.
 */
async function checkOtp(userId, purpose, code, db) {
  const row = await repo.findActiveOtpForUpdate(userId, purpose, db);
  if (!row) return OTP_OUTCOME.INVALID;
  if (row.attempts >= otp.OTP_MAX_ATTEMPTS) return OTP_OUTCOME.LOCKED;
  if (!otp.hashesEqual(row.code_hash, otp.hashOtp(userId, purpose, code))) {
    await repo.incrementOtpAttempts(row.id, db);
    return row.attempts + 1 >= otp.OTP_MAX_ATTEMPTS ? OTP_OUTCOME.LOCKED : OTP_OUTCOME.INVALID;
  }
  await repo.consumeOtp(row.id, db);
  return OTP_OUTCOME.OK;
}

function throwForOtpOutcome(outcome) {
  if (outcome === OTP_OUTCOME.LOCKED) throw lockedOtp();
  if (outcome !== OTP_OUTCOME.OK) throw invalidOtp();
}

// ---------------------------------------------------------------------------

async function register({ email, password, dateOfBirth }) {
  if (!isAdult(dateOfBirth)) {
    throw ApiError.unprocessable('You must be 18 or older to use BHET.', 'UNDERAGE');
  }
  const passwordHash = await bcrypt.hash(password, env.BCRYPT_COST);

  let userId;
  let code;
  try {
    ({ userId, code } = await withTransaction(async (db) => {
      const id = await usersRepo.create({ email, passwordHash, dateOfBirth }, db);
      return { userId: id, code: await issueOtp(id, 'VERIFY_EMAIL', db) };
    }));
  } catch (err) {
    if (err.code === 'ER_DUP_ENTRY') {
      throw ApiError.conflict('An account with this email already exists', 'EMAIL_TAKEN');
    }
    throw err;
  }

  otp.deliverOtp({ email, purpose: 'VERIFY_EMAIL', code });
  const user = await usersRepo.findById(userId);
  return { user: toAccountDto(user), emailVerificationRequired: true, ...otp.devOtpField(code) };
}

async function verifyEmail({ email, otp: code }) {
  const user = await usersRepo.findByEmail(email);
  if (!user || user.status === 'DELETED') throw invalidOtp();
  if (user.email_verified) return { emailVerified: true };

  const outcome = await withTransaction(async (db) => {
    const result = await checkOtp(user.id, 'VERIFY_EMAIL', code, db);
    if (result === OTP_OUTCOME.OK) await usersRepo.markEmailVerified(user.id, db);
    return result;
  });
  throwForOtpOutcome(outcome);
  return { emailVerified: true };
}

/** Always answers the same way, whether or not the account exists or needs a code. */
async function sendCode(email, purpose) {
  const user = await usersRepo.findByEmail(email);
  const eligible =
    user &&
    user.status === 'ACTIVE' &&
    (purpose === 'RESET_PASSWORD' || (purpose === 'VERIFY_EMAIL' && !user.email_verified));

  let code = null;
  if (eligible) {
    code = await withTransaction((db) => issueOtp(user.id, purpose, db));
    if (code) otp.deliverOtp({ email, purpose, code });
  }
  return { message: GENERIC_CODE_SENT, ...otp.devOtpField(code) };
}

async function resendOtp({ email, purpose }) {
  return sendCode(email, purpose);
}

async function forgotPassword({ email }) {
  return sendCode(email, 'RESET_PASSWORD');
}

async function login({ email, password }, { userAgent } = {}) {
  const user = await usersRepo.findByEmail(email);
  if (!user || user.status === 'DELETED') {
    await bcrypt.compare(password, await dummyHash());
    throw invalidCredentials();
  }
  if (!(await bcrypt.compare(password, user.password_hash))) throw invalidCredentials();
  // Status is revealed only after the correct password.
  if (user.status === 'SUSPENDED') throw suspended();
  if (!user.email_verified) {
    throw ApiError.forbidden('Please verify your email before logging in', 'EMAIL_NOT_VERIFIED');
  }

  const pair = await withTransaction(async (db) => {
    await repo.deleteExpiredRefreshTokens(user.id, db);
    return issueTokenPair(user.id, userAgent, db);
  });
  await usersRepo.touchLastActive(user.id);

  return {
    ...pair,
    user: toAccountDto(user),
    profileComplete: Boolean(user.profile_complete),
  };
}

/**
 * Rotation: every refresh token works once. Presenting an already-rotated
 * token means it was copied (or replayed), so every session of that user is
 * revoked and they must log in again. A token that was closed for another
 * reason (logout, password change) is just invalid and affects nothing else.
 */
async function refresh({ refreshToken }, { userAgent } = {}) {
  const tokenHash = tokens.hashRefreshToken(refreshToken);

  const result = await withTransaction(async (db) => {
    const row = await repo.findRefreshTokenForUpdate(tokenHash, db);
    if (!row) return { error: invalidRefreshToken() };
    if (row.rotated_at) {
      await repo.revokeAllRefreshTokens(row.user_id, db);
      return {
        error: ApiError.unauthorized(
          'This session was used from somewhere else and has been closed. Please log in again.',
          'REFRESH_TOKEN_REUSED',
        ),
      };
    }
    if (row.revoked_at) return { error: invalidRefreshToken() };
    if (row.expired) {
      await repo.revokeRefreshTokenById(row.id, db);
      return { error: invalidRefreshToken() };
    }

    const user = await usersRepo.findAuthStateById(row.user_id, db);
    if (!user || user.status === 'DELETED') return { error: invalidRefreshToken() };
    if (user.status === 'SUSPENDED') {
      await repo.revokeAllRefreshTokens(user.id, db);
      return { error: suspended() };
    }
    await repo.markRefreshTokenRotated(row.id, db);
    return { pair: await issueTokenPair(user.id, userAgent, db) };
  });

  // Thrown after commit so revocations are kept.
  if (result.error) throw result.error;
  return result.pair;
}

/** Idempotent: unknown or already revoked tokens are ignored. */
async function logout({ refreshToken }) {
  await repo.revokeRefreshTokenByHash(tokens.hashRefreshToken(refreshToken));
}

async function resetPassword({ email, otp: code, newPassword }) {
  const user = await usersRepo.findByEmail(email);
  if (!user || user.status !== 'ACTIVE') throw invalidOtp();
  const passwordHash = await bcrypt.hash(newPassword, env.BCRYPT_COST);

  const outcome = await withTransaction(async (db) => {
    const result = await checkOtp(user.id, 'RESET_PASSWORD', code, db);
    if (result === OTP_OUTCOME.OK) {
      await usersRepo.updatePasswordHash(user.id, passwordHash, db);
      // Receiving the code proves the user controls this inbox.
      await usersRepo.markEmailVerified(user.id, db);
      await repo.revokeAllRefreshTokens(user.id, db);
      await repo.invalidateOtps(user.id, 'RESET_PASSWORD', db);
    }
    return result;
  });
  throwForOtpOutcome(outcome);
  return { passwordReset: true };
}

/**
 * Signs out every other session and returns a new token pair for this one.
 * A wrong current password is a 400 (not 401) so the app's "401 means refresh"
 * logic does not kick in.
 */
async function changePassword(userId, { currentPassword, newPassword }, { userAgent } = {}) {
  const user = await usersRepo.findById(userId);
  if (!user) throw ApiError.unauthorized('Account not found');
  if (!(await bcrypt.compare(currentPassword, user.password_hash))) {
    throw ApiError.badRequest('Current password is incorrect', 'WRONG_PASSWORD');
  }
  if (currentPassword === newPassword) {
    throw ApiError.unprocessable(
      'New password must be different from the current one',
      'PASSWORD_UNCHANGED',
    );
  }
  const passwordHash = await bcrypt.hash(newPassword, env.BCRYPT_COST);

  return withTransaction(async (db) => {
    await usersRepo.updatePasswordHash(user.id, passwordHash, db);
    await repo.revokeAllRefreshTokens(user.id, db);
    return issueTokenPair(user.id, userAgent, db);
  });
}

module.exports = {
  register,
  verifyEmail,
  resendOtp,
  forgotPassword,
  login,
  refresh,
  logout,
  resetPassword,
  changePassword,
};
