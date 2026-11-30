'use strict';

const jwt = require('jsonwebtoken');
const { env } = require('../src/config/env');
const { ageOn, isAdult, isNotInFuture } = require('../src/utils/age');
const otp = require('../src/utils/otp');
const tokens = require('../src/utils/tokens');

const day = (iso) => new Date(`${iso}T12:00:00Z`);

describe('age', () => {
  it('counts whole years and turns 18 exactly on the birthday', () => {
    expect(ageOn('2008-11-26', day('2026-11-25'))).toBe(17);
    expect(ageOn('2008-11-26', day('2026-11-26'))).toBe(18);
    expect(isAdult('2008-11-27', day('2026-11-26'))).toBe(false);
    expect(isAdult('2008-11-26', day('2026-11-26'))).toBe(true);
  });

  it('treats a 29 February birthday as reached on 1 March in non-leap years', () => {
    expect(ageOn('2008-02-29', day('2026-02-28'))).toBe(17);
    expect(ageOn('2008-02-29', day('2026-03-01'))).toBe(18);
    expect(ageOn('2008-02-29', day('2028-02-29'))).toBe(20);
  });

  it('rejects future dates', () => {
    expect(isNotInFuture('2026-11-26', day('2026-11-26'))).toBe(true);
    expect(isNotInFuture('2026-11-27', day('2026-11-26'))).toBe(false);
  });
});

describe('otp utils', () => {
  it('generates 6-digit codes, including leading zeros', () => {
    for (let i = 0; i < 500; i += 1) {
      expect(otp.generateOtpCode()).toMatch(/^\d{6}$/);
    }
  });

  it('binds the hash to user, purpose and code', () => {
    const base = otp.hashOtp(1, 'VERIFY_EMAIL', '123456');
    expect(base).toMatch(/^[0-9a-f]{64}$/);
    expect(base).not.toContain('123456');
    expect(otp.hashOtp(1, 'VERIFY_EMAIL', '123456')).toBe(base);
    expect(otp.hashOtp(2, 'VERIFY_EMAIL', '123456')).not.toBe(base);
    expect(otp.hashOtp(1, 'RESET_PASSWORD', '123456')).not.toBe(base);
    expect(otp.hashOtp(1, 'VERIFY_EMAIL', '123457')).not.toBe(base);
  });

  it('compares hashes safely', () => {
    const a = otp.hashOtp(1, 'VERIFY_EMAIL', '000001');
    expect(otp.hashesEqual(a, a)).toBe(true);
    expect(otp.hashesEqual(a, otp.hashOtp(1, 'VERIFY_EMAIL', '000002'))).toBe(false);
    expect(otp.hashesEqual(a, 'abcd')).toBe(false);
  });

  it('exposes the code in the response only in development', () => {
    expect(otp.devOtpField('123456', 'development')).toEqual({ devOtp: '123456' });
    expect(otp.devOtpField('123456', 'test')).toEqual({});
    expect(otp.devOtpField('123456', 'production')).toEqual({});
    expect(otp.devOtpField(null, 'development')).toEqual({});
  });
});

describe('tokens', () => {
  it('signs and verifies access tokens', () => {
    const token = tokens.signAccessToken(42);
    expect(tokens.verifyAccessToken(token)).toEqual({ userId: 42 });
    const decoded = jwt.decode(token, { complete: true });
    expect(decoded.header.alg).toBe('HS256');
    expect(decoded.payload.exp - decoded.payload.iat).toBe(15 * 60);
  });

  it('rejects tokens signed with another secret, audience or algorithm', () => {
    const wrongSecret = jwt.sign({}, env.JWT_REFRESH_SECRET, {
      subject: '42',
      issuer: tokens.ISSUER,
      audience: tokens.AUDIENCE,
    });
    expect(() => tokens.verifyAccessToken(wrongSecret)).toThrow(jwt.JsonWebTokenError);

    const wrongAudience = jwt.sign({}, env.JWT_ACCESS_SECRET, {
      subject: '42',
      issuer: tokens.ISSUER,
      audience: 'someone-else',
    });
    expect(() => tokens.verifyAccessToken(wrongAudience)).toThrow(jwt.JsonWebTokenError);

    const header = Buffer.from('{"alg":"none","typ":"JWT"}').toString('base64url');
    const payload = Buffer.from(
      JSON.stringify({ sub: '42', iss: tokens.ISSUER, aud: tokens.AUDIENCE }),
    ).toString('base64url');
    expect(() => tokens.verifyAccessToken(`${header}.${payload}.`)).toThrow(jwt.JsonWebTokenError);
  });

  it('rejects a non-numeric subject', () => {
    const token = jwt.sign({}, env.JWT_ACCESS_SECRET, {
      subject: 'admin',
      issuer: tokens.ISSUER,
      audience: tokens.AUDIENCE,
    });
    expect(() => tokens.verifyAccessToken(token)).toThrow(jwt.JsonWebTokenError);
  });

  it('creates unguessable refresh tokens and hashes them deterministically', () => {
    const a = tokens.createRefreshToken();
    const b = tokens.createRefreshToken();
    expect(a).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(a).not.toBe(b);
    expect(tokens.hashRefreshToken(a)).toMatch(/^[0-9a-f]{64}$/);
    expect(tokens.hashRefreshToken(a)).toBe(tokens.hashRefreshToken(a));
    expect(tokens.hashRefreshToken(a)).not.toBe(tokens.hashRefreshToken(b));
  });
});
