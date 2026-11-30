'use strict';

const { z } = require('zod');
const { MAX_AGE, ageOn, isNotInFuture } = require('../../utils/age');
const { OTP_PURPOSES } = require('../../utils/otp');

/** Trimmed, lower-cased email. 254 characters is the practical maximum (RFC 5321). */
const email = z
  .string({ error: 'Email is required' })
  .trim()
  .toLowerCase()
  .max(254, { error: 'Email is too long' })
  .pipe(z.email({ error: 'Enter a valid email address' }));

/**
 * At least 8 characters with at least one letter and one digit. bcrypt only
 * uses the first 72 bytes, so longer passwords are rejected rather than
 * silently truncated.
 */
const password = z
  .string({ error: 'Password is required' })
  .min(8, { error: 'Password must be at least 8 characters' })
  .regex(/\p{L}/u, { error: 'Password must contain at least one letter' })
  .regex(/\p{Nd}/u, { error: 'Password must contain at least one number' })
  .refine((value) => Buffer.byteLength(value, 'utf8') <= 72, {
    error: 'Password must be at most 72 bytes',
  });

/** Calendar date, not in the future, plausible. The 18+ rule is checked in the service (UNDERAGE). */
const dateOfBirth = z
  .string({ error: 'Date of birth is required' })
  .pipe(z.iso.date({ error: 'Date of birth must be a real date in YYYY-MM-DD format' }))
  // `pipe` runs these only on a well-formed date (zod 4 would otherwise still run refinements).
  .pipe(
    z
      .string()
      .refine((value) => isNotInFuture(value), { error: 'Date of birth cannot be in the future' })
      .refine((value) => ageOn(value) <= MAX_AGE, { error: 'Enter your real date of birth' }),
  );

const otp = z
  .string({ error: 'Code is required' })
  .trim()
  .regex(/^\d{6}$/, { error: 'The code has 6 digits' });

const refreshToken = z
  .string({ error: 'Refresh token is required' })
  .min(20, { error: 'Invalid refresh token' })
  .max(200, { error: 'Invalid refresh token' });

const register = z.object({ email, password, dateOfBirth });

const verifyEmail = z.object({ email, otp });

const resendOtp = z.object({
  email,
  purpose: z.enum(OTP_PURPOSES, { error: 'purpose must be VERIFY_EMAIL or RESET_PASSWORD' }),
});

const login = z.object({
  email,
  // Any non-empty string: policy rules apply when setting a password, not when checking one.
  password: z.string({ error: 'Password is required' }).min(1, { error: 'Password is required' }),
});

const refresh = z.object({ refreshToken });

const logout = z.object({ refreshToken });

const forgotPassword = z.object({ email });

const resetPassword = z.object({ email, otp, newPassword: password });

const changePassword = z.object({
  currentPassword: z
    .string({ error: 'Current password is required' })
    .min(1, { error: 'Current password is required' }),
  newPassword: password,
});

module.exports = {
  register,
  verifyEmail,
  resendOtp,
  login,
  refresh,
  logout,
  forgotPassword,
  resetPassword,
  changePassword,
};
