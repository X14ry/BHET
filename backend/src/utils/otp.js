'use strict';

/**
 * One-time codes for email verification and password reset.
 *
 * SIMULATED DELIVERY: this MVP has no email provider. In development the code
 * is printed to the server console (one clearly labelled line) and returned in
 * the API response as `devOtp`. In test nothing is printed. In production the
 * code is NOT sent anywhere and an error is logged, so a real deployment must
 * add an email provider in `deliverOtp`.
 */
const crypto = require('crypto');
const { env } = require('../config/env');
const logger = require('../config/logger');

const OTP_PURPOSES = Object.freeze(['VERIFY_EMAIL', 'RESET_PASSWORD']);
const OTP_TTL_MINUTES = 10;
const OTP_MAX_ATTEMPTS = 5;
const OTP_RESEND_COOLDOWN_SECONDS = 60;

/** Uniformly random 6-digit code; leading zeros are allowed. */
function generateOtpCode() {
  return String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
}

/**
 * Keyed hash of a code. The user id and purpose are part of the input, so a
 * code is only valid for the account and purpose it was issued for. A plain
 * SHA-256 of a 6-digit code could be reversed by trying all 10^6 values, so
 * the hash is an HMAC keyed with a server secret.
 */
function hashOtp(userId, purpose, code) {
  return crypto
    .createHmac('sha256', env.JWT_REFRESH_SECRET)
    .update(`otp:${userId}:${purpose}:${code}`)
    .digest('hex');
}

/** Constant-time comparison of two hex digests of equal length. */
function hashesEqual(a, b) {
  const left = Buffer.from(a, 'hex');
  const right = Buffer.from(b, 'hex');
  return left.length === right.length && crypto.timingSafeEqual(left, right);
}

const PURPOSE_LABEL = {
  VERIFY_EMAIL: 'email verification',
  RESET_PASSWORD: 'password reset',
};

/** Sends a code to the user. Simulated, see the file header. */
function deliverOtp({ email, purpose, code }) {
  if (env.NODE_ENV === 'development') {
    logger.warn(
      `[DEV ONLY, simulated email] ${PURPOSE_LABEL[purpose]} code for ${email}: ${code} ` +
        `(valid ${OTP_TTL_MINUTES} minutes)`,
    );
  } else if (env.NODE_ENV === 'production') {
    logger.error(
      { purpose },
      'Email delivery is not configured in this MVP; the one-time code was NOT sent',
    );
  }
}

/** `{ devOtp }` in development only, otherwise `{}`. Spread it into a response. */
function devOtpField(code, nodeEnv = env.NODE_ENV) {
  return nodeEnv === 'development' && code ? { devOtp: code } : {};
}

module.exports = {
  OTP_PURPOSES,
  OTP_TTL_MINUTES,
  OTP_MAX_ATTEMPTS,
  OTP_RESEND_COOLDOWN_SECONDS,
  generateOtpCode,
  hashOtp,
  hashesEqual,
  deliverOtp,
  devOtpField,
};
