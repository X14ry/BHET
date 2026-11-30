'use strict';

/**
 * Rate limiters. Counters live in process memory, which is fine for the
 * single-instance MVP; they reset when the server restarts.
 */
const rateLimit = require('express-rate-limit');
const { env } = require('../config/env');
const ApiError = require('../utils/ApiError');

const FIFTEEN_MINUTES = 15 * 60 * 1000;

function rejectWith(message) {
  return (req, res, next) => {
    next(ApiError.tooManyRequests(message));
  };
}

/** Key = client IP + normalised email from the body, so one attacker can't lock out other users. */
function ipAndEmailKey(req) {
  const email = typeof req.body?.email === 'string' ? req.body.email.trim().toLowerCase() : '';
  return `${req.ip}|${email}`;
}

/** Global limit: 300 requests per 15 minutes per IP (disabled in tests). */
const globalLimiter = rateLimit({
  windowMs: FIFTEEN_MINUTES,
  limit: 300,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  skip: () => env.NODE_ENV === 'test',
  handler: rejectWith(),
});

/** Login: 10 failed attempts per 15 minutes per IP + email. Successful logins are not counted. */
const loginLimiter = rateLimit({
  windowMs: FIFTEEN_MINUTES,
  limit: 10,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  keyGenerator: ipAndEmailKey,
  skipSuccessfulRequests: true,
  handler: rejectWith('Too many login attempts. Please wait 15 minutes and try again.'),
});

/** Code checks (verify email, reset password): 10 per 15 minutes per IP + email. */
const otpCheckLimiter = rateLimit({
  windowMs: FIFTEEN_MINUTES,
  limit: 10,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  keyGenerator: ipAndEmailKey,
  handler: rejectWith('Too many code attempts. Please wait 15 minutes and try again.'),
});

/** Code sends (resend, forgot password): 5 per 15 minutes per IP + email. */
const otpSendLimiter = rateLimit({
  windowMs: FIFTEEN_MINUTES,
  limit: 5,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  keyGenerator: ipAndEmailKey,
  handler: rejectWith('Too many code requests. Please wait 15 minutes and try again.'),
});

/** Chat over REST: 20 messages per 10 seconds per user (the socket path has its own limiter). */
const MESSAGE_LIMIT = Object.freeze({ count: 20, windowMs: 10 * 1000 });

const messageLimiter = rateLimit({
  windowMs: MESSAGE_LIMIT.windowMs,
  limit: MESSAGE_LIMIT.count,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  keyGenerator: (req) => `user:${req.user.id}`,
  handler: rejectWith('You are sending messages too fast. Please slow down.'),
});

/**
 * Actions confirmed with the password while signed in (account deletion):
 * 5 failed attempts per 15 minutes per user, so a stolen access token can't
 * be used to guess the password.
 */
const passwordConfirmLimiter = rateLimit({
  windowMs: FIFTEEN_MINUTES,
  limit: 5,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  keyGenerator: (req) => `user:${req.user.id}`,
  skipSuccessfulRequests: true,
  handler: rejectWith('Too many attempts. Please wait 15 minutes and try again.'),
});

module.exports = {
  passwordConfirmLimiter,
  globalLimiter,
  loginLimiter,
  otpCheckLimiter,
  otpSendLimiter,
  messageLimiter,
  MESSAGE_LIMIT,
};
