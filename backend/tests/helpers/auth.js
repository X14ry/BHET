'use strict';

/**
 * Test helpers for auth flows. One-time codes are captured by spying on
 * `otp.generateOtpCode`, because the API returns them only in development.
 */
const request = require('supertest');
const app = require('../../src/app');
const otp = require('../../src/utils/otp');

const PASSWORD = 'Sunrise2026';

const realGenerate = otp.generateOtpCode;
const issuedCodes = [];

/** Call once per test file (in beforeAll); records every code the service issues. */
function captureOtpCodes() {
  jest.spyOn(otp, 'generateOtpCode').mockImplementation(() => {
    const code = realGenerate();
    issuedCodes.push(code);
    return code;
  });
}

function lastOtpCode() {
  return issuedCodes[issuedCodes.length - 1];
}

let sequence = 0;
function uniqueEmail(tag = 'user') {
  sequence += 1;
  return `${tag}.${Date.now().toString(36)}.${sequence}@example.test`;
}

/** YYYY-MM-DD for `years` years ago (UTC), shifted by `dayOffset` days. */
function dobYearsAgo(years, dayOffset = 0) {
  const now = new Date();
  const date = new Date(
    Date.UTC(now.getUTCFullYear() - years, now.getUTCMonth(), now.getUTCDate() + dayOffset),
  );
  return date.toISOString().slice(0, 10);
}

function post(path, body, accessToken) {
  const req = request(app).post(`/api/v1${path}`).set('User-Agent', 'jest-supertest');
  if (accessToken) req.set('Authorization', `Bearer ${accessToken}`);
  return req.send(body);
}

async function registerUser({ email = uniqueEmail(), password = PASSWORD, dateOfBirth } = {}) {
  const res = await post('/auth/register', {
    email,
    password,
    dateOfBirth: dateOfBirth ?? dobYearsAgo(25),
  });
  if (res.status !== 201) throw new Error(`register failed: ${res.status} ${res.text}`);
  return { email, password, userId: res.body.data.user.id, code: lastOtpCode(), res };
}

async function createVerifiedUser(options) {
  const user = await registerUser(options);
  const res = await post('/auth/verify-email', { email: user.email, otp: user.code });
  if (res.status !== 200) throw new Error(`verify failed: ${res.status} ${res.text}`);
  return user;
}

async function loginUser({ email, password = PASSWORD }) {
  const res = await post('/auth/login', { email, password });
  if (res.status !== 200) throw new Error(`login failed: ${res.status} ${res.text}`);
  return res.body.data;
}

/** A verified, logged-in user: `{ userId, email, password, accessToken, refreshToken }`. */
async function createSession(options) {
  const user = await createVerifiedUser(options);
  const { accessToken, refreshToken } = await loginUser(user);
  return { ...user, accessToken, refreshToken };
}

/** supertest request with the bearer token set, e.g. `authed(token).get('/me')`. */
function authed(accessToken) {
  const withAuth = (req) => req.set('Authorization', `Bearer ${accessToken}`);
  return {
    get: (path) => withAuth(request(app).get(`/api/v1${path}`)),
    put: (path) => withAuth(request(app).put(`/api/v1${path}`)),
    post: (path) => withAuth(request(app).post(`/api/v1${path}`)),
    patch: (path) => withAuth(request(app).patch(`/api/v1${path}`)),
    delete: (path) => withAuth(request(app).delete(`/api/v1${path}`)),
  };
}

module.exports = {
  PASSWORD,
  createSession,
  authed,
  captureOtpCodes,
  lastOtpCode,
  uniqueEmail,
  dobYearsAgo,
  post,
  registerUser,
  createVerifiedUser,
  loginUser,
};
