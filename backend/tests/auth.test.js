'use strict';

const jwt = require('jsonwebtoken');
const { env } = require('../src/config/env');
const { pool, closePool } = require('../src/config/db');
const tokens = require('../src/utils/tokens');
const {
  PASSWORD,
  captureOtpCodes,
  lastOtpCode,
  uniqueEmail,
  dobYearsAgo,
  post,
  registerUser,
  createVerifiedUser,
  loginUser,
} = require('./helpers/auth');

beforeAll(() => {
  captureOtpCodes();
});

afterAll(async () => {
  jest.restoreAllMocks();
  await closePool();
});

async function queryOne(sql, params) {
  const [rows] = await pool.query(sql, params);
  return rows[0];
}

const otpCount = async (userId, purpose) =>
  (
    await queryOne('SELECT COUNT(*) AS n FROM otp_codes WHERE user_id = ? AND purpose = ?', [
      userId,
      purpose,
    ])
  ).n;

const wrongCode = (code) => (code === '000000' ? '111111' : '000000');

// ---------------------------------------------------------------------------

describe('POST /auth/register', () => {
  it('creates an unverified account and returns it without secrets', async () => {
    const email = uniqueEmail('reg');
    const res = await post('/auth/register', {
      email,
      password: PASSWORD,
      dateOfBirth: dobYearsAgo(25),
    });

    expect(res.status).toBe(201);
    expect(res.body.data.emailVerificationRequired).toBe(true);
    expect(res.body.data.user).toMatchObject({
      email,
      role: 'USER',
      status: 'ACTIVE',
      emailVerified: false,
      dateOfBirth: dobYearsAgo(25),
      age: 25,
    });
    expect(res.body.data.devOtp).toBeUndefined(); // only in development
    expect(JSON.stringify(res.body)).not.toMatch(/password|hash/i);
  });

  it('stores a bcrypt hash and a hashed verification code, never the plain values', async () => {
    const { userId, code } = await registerUser();
    const user = await queryOne('SELECT password_hash FROM users WHERE id = ?', [userId]);
    expect(user.password_hash).toMatch(/^\$2b\$\d{2}\$/);
    expect(user.password_hash).not.toContain(PASSWORD);

    const row = await queryOne('SELECT code_hash, expires_at FROM otp_codes WHERE user_id = ?', [
      userId,
    ]);
    expect(row.code_hash).toMatch(/^[0-9a-f]{64}$/);
    expect(row.code_hash).not.toContain(code);
    const minutesLeft = (row.expires_at.getTime() - Date.now()) / 60000;
    expect(minutesLeft).toBeGreaterThan(9);
    expect(minutesLeft).toBeLessThanOrEqual(10);
  });

  it('normalises the email and rejects duplicates case-insensitively', async () => {
    const email = uniqueEmail('dup');
    const first = await post('/auth/register', {
      email: `  ${email.toUpperCase()} `,
      password: PASSWORD,
      dateOfBirth: dobYearsAgo(30),
    });
    expect(first.status).toBe(201);
    expect(first.body.data.user.email).toBe(email);

    const second = await post('/auth/register', {
      email,
      password: PASSWORD,
      dateOfBirth: dobYearsAgo(30),
    });
    expect(second.status).toBe(409);
    expect(second.body.error.code).toBe('EMAIL_TAKEN');
  });

  it('rejects users under 18 with UNDERAGE and accepts 18-year-olds', async () => {
    const minor = await post('/auth/register', {
      email: uniqueEmail('minor'),
      password: PASSWORD,
      dateOfBirth: dobYearsAgo(18, 1), // 18th birthday is tomorrow
    });
    expect(minor.status).toBe(422);
    expect(minor.body.error.code).toBe('UNDERAGE');

    const adult = await post('/auth/register', {
      email: uniqueEmail('adult'),
      password: PASSWORD,
      dateOfBirth: dobYearsAgo(18, -1),
    });
    expect(adult.status).toBe(201);
    expect(adult.body.data.user.age).toBe(18);
  });

  it.each([
    ['no number', { password: 'onlyletters' }, 'password'],
    ['no letter', { password: '12345678' }, 'password'],
    ['too short', { password: 'ab1' }, 'password'],
    ['over 72 bytes', { password: `a1${'x'.repeat(71)}` }, 'password'],
    ['bad email', { email: 'not-an-email' }, 'email'],
    ['impossible date', { dateOfBirth: '2001-02-30' }, 'dateOfBirth'],
    ['wrong date format', { dateOfBirth: '01/02/2001' }, 'dateOfBirth'],
    ['future date', { dateOfBirth: dobYearsAgo(-1) }, 'dateOfBirth'],
    ['implausible age', { dateOfBirth: '1890-01-01' }, 'dateOfBirth'],
    ['missing field', { dateOfBirth: undefined }, 'dateOfBirth'],
  ])('returns 422 VALIDATION_ERROR for %s', async (_label, override, field) => {
    const res = await post('/auth/register', {
      email: uniqueEmail('invalid'),
      password: PASSWORD,
      dateOfBirth: dobYearsAgo(25),
      ...override,
    });
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
    expect(res.body.error.details.map((d) => d.path)).toContain(field);
  });
});

describe('POST /auth/verify-email', () => {
  it('verifies with the right code and is idempotent afterwards', async () => {
    const { email, code, userId } = await registerUser();
    const res = await post('/auth/verify-email', { email, otp: code });
    expect(res.status).toBe(200);
    expect(res.body.data).toEqual({ emailVerified: true });
    const row = await queryOne('SELECT email_verified FROM users WHERE id = ?', [userId]);
    expect(row.email_verified).toBe(1);

    const again = await post('/auth/verify-email', { email, otp: code });
    expect(again.status).toBe(200);
  });

  it('rejects a wrong code and counts the attempt', async () => {
    const { email, code, userId } = await registerUser();
    const res = await post('/auth/verify-email', { email, otp: wrongCode(code) });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('INVALID_OTP');
    const row = await queryOne(
      'SELECT attempts FROM otp_codes WHERE user_id = ? AND consumed_at IS NULL',
      [userId],
    );
    expect(row.attempts).toBe(1);
  });

  it('locks the code after 5 wrong attempts, even if the right code follows', async () => {
    const { email, code } = await registerUser();
    const codes = [];
    for (let i = 0; i < 5; i += 1) {
      const res = await post('/auth/verify-email', { email, otp: wrongCode(code) });
      codes.push(res.body.error.code);
    }
    expect(codes).toEqual([
      'INVALID_OTP',
      'INVALID_OTP',
      'INVALID_OTP',
      'INVALID_OTP',
      'OTP_LOCKED',
    ]);

    const res = await post('/auth/verify-email', { email, otp: code });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('OTP_LOCKED');
  });

  it('rejects an expired code', async () => {
    const { email, code, userId } = await registerUser();
    await pool.query(
      'UPDATE otp_codes SET expires_at = CURRENT_TIMESTAMP(3) - INTERVAL 1 SECOND WHERE user_id = ?',
      [userId],
    );
    const res = await post('/auth/verify-email', { email, otp: code });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('INVALID_OTP');
  });

  it('gives the same answer for an unknown email', async () => {
    const res = await post('/auth/verify-email', { email: uniqueEmail('ghost'), otp: '123456' });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('INVALID_OTP');
  });

  it('validates the code format', async () => {
    const res = await post('/auth/verify-email', { email: uniqueEmail(), otp: '12ab' });
    expect(res.status).toBe(422);
    expect(res.body.error.details[0].path).toBe('otp');
  });
});

describe('POST /auth/resend-otp', () => {
  it('answers identically for unknown and known emails', async () => {
    const { email } = await registerUser();
    const known = await post('/auth/resend-otp', { email, purpose: 'VERIFY_EMAIL' });
    const unknown = await post('/auth/resend-otp', {
      email: uniqueEmail('ghost'),
      purpose: 'VERIFY_EMAIL',
    });
    expect(known.status).toBe(200);
    expect(unknown.status).toBe(200);
    expect(known.body).toEqual(unknown.body);
  });

  it('respects the 60 s cooldown, then issues a new code that replaces the old one', async () => {
    const { email, code: firstCode, userId } = await registerUser();

    await post('/auth/resend-otp', { email, purpose: 'VERIFY_EMAIL' });
    expect(await otpCount(userId, 'VERIFY_EMAIL')).toBe(1); // still in cooldown

    await pool.query(
      'UPDATE otp_codes SET created_at = CURRENT_TIMESTAMP(3) - INTERVAL 2 MINUTE WHERE user_id = ?',
      [userId],
    );
    const res = await post('/auth/resend-otp', { email, purpose: 'VERIFY_EMAIL' });
    expect(res.status).toBe(200);
    const secondCode = lastOtpCode();
    expect(await otpCount(userId, 'VERIFY_EMAIL')).toBe(2);

    if (secondCode !== firstCode) {
      const old = await post('/auth/verify-email', { email, otp: firstCode });
      expect(old.body.error.code).toBe('INVALID_OTP');
    }
    const ok = await post('/auth/verify-email', { email, otp: secondCode });
    expect(ok.status).toBe(200);
  });

  it('does not send verification codes to already verified accounts', async () => {
    const { email, userId } = await createVerifiedUser();
    await pool.query('DELETE FROM otp_codes WHERE user_id = ?', [userId]);
    await post('/auth/resend-otp', { email, purpose: 'VERIFY_EMAIL' });
    expect(await otpCount(userId, 'VERIFY_EMAIL')).toBe(0);
  });

  it('rejects an unknown purpose', async () => {
    const res = await post('/auth/resend-otp', { email: uniqueEmail(), purpose: 'LOGIN' });
    expect(res.status).toBe(422);
    expect(res.body.error.details[0].path).toBe('purpose');
  });

  it('limits code requests to 5 per 15 minutes per email', async () => {
    const email = uniqueEmail('spam');
    const statuses = [];
    for (let i = 0; i < 6; i += 1) {
      const res = await post('/auth/resend-otp', { email, purpose: 'VERIFY_EMAIL' });
      statuses.push(res.status);
    }
    expect(statuses).toEqual([200, 200, 200, 200, 200, 429]);
  });
});

describe('POST /auth/login', () => {
  it('returns a token pair, the account and profileComplete', async () => {
    const { email, userId } = await createVerifiedUser();
    const res = await post('/auth/login', { email, password: PASSWORD });

    expect(res.status).toBe(200);
    const { accessToken, refreshToken, user, profileComplete } = res.body.data;
    expect(user).toMatchObject({ id: userId, email, emailVerified: true });
    expect(profileComplete).toBe(false);
    expect(tokens.verifyAccessToken(accessToken)).toEqual({ userId });

    const stored = await queryOne(
      'SELECT token_hash, user_agent, expires_at FROM refresh_tokens WHERE user_id = ?',
      [userId],
    );
    expect(stored.token_hash).toBe(tokens.hashRefreshToken(refreshToken));
    expect(stored.token_hash).not.toBe(refreshToken);
    expect(stored.user_agent).toBe('jest-supertest');
    const days = (stored.expires_at.getTime() - Date.now()) / 86_400_000;
    expect(Math.round(days)).toBe(30);

    const active = await queryOne('SELECT last_active_at FROM users WHERE id = ?', [userId]);
    expect(active.last_active_at).not.toBeNull();
  });

  it('accepts the email in any case', async () => {
    const { email } = await createVerifiedUser();
    const res = await post('/auth/login', { email: email.toUpperCase(), password: PASSWORD });
    expect(res.status).toBe(200);
  });

  it('gives the same 401 for a wrong password and an unknown email', async () => {
    const { email } = await createVerifiedUser();
    const wrong = await post('/auth/login', { email, password: 'Wrong12345' });
    const unknown = await post('/auth/login', { email: uniqueEmail('ghost'), password: PASSWORD });
    expect(wrong.status).toBe(401);
    expect(unknown.status).toBe(401);
    expect(wrong.body).toEqual(unknown.body);
    expect(wrong.body.error.code).toBe('INVALID_CREDENTIALS');
  });

  it('requires a verified email', async () => {
    const { email } = await registerUser();
    const res = await post('/auth/login', { email, password: PASSWORD });
    expect(res.status).toBe(403);
    expect(res.body.error.code).toBe('EMAIL_NOT_VERIFIED');
  });

  it('blocks suspended accounts, but only after the right password', async () => {
    const { email, userId } = await createVerifiedUser();
    await pool.query("UPDATE users SET status = 'SUSPENDED' WHERE id = ?", [userId]);
    const wrong = await post('/auth/login', { email, password: 'Wrong12345' });
    expect(wrong.body.error.code).toBe('INVALID_CREDENTIALS');
    const right = await post('/auth/login', { email, password: PASSWORD });
    expect(right.status).toBe(403);
    expect(right.body.error.code).toBe('ACCOUNT_SUSPENDED');
  });

  it('throttles after 10 failed attempts per IP + email, without affecting other emails', async () => {
    const { email } = await createVerifiedUser();
    for (let i = 0; i < 10; i += 1) {
      const res = await post('/auth/login', { email, password: 'Wrong12345' });
      expect(res.status).toBe(401);
    }
    const blocked = await post('/auth/login', { email, password: PASSWORD });
    expect(blocked.status).toBe(429);
    expect(blocked.body.error.code).toBe('RATE_LIMITED');
    expect(blocked.headers.ratelimit).toBeDefined();

    const other = await createVerifiedUser();
    const ok = await post('/auth/login', { email: other.email, password: PASSWORD });
    expect(ok.status).toBe(200);
  });

  it('does not count successful logins towards the limit', async () => {
    const { email } = await createVerifiedUser();
    for (let i = 0; i < 11; i += 1) {
      const res = await post('/auth/login', { email, password: PASSWORD });
      expect(res.status).toBe(200);
    }
  });
});

describe('requireAuth (via POST /auth/change-password)', () => {
  const body = { currentPassword: PASSWORD, newPassword: 'Moonrise2027' };
  const sign = (payload, options) =>
    jwt.sign(payload, env.JWT_ACCESS_SECRET, {
      issuer: tokens.ISSUER,
      audience: tokens.AUDIENCE,
      ...options,
    });

  it('requires a bearer token', async () => {
    const res = await post('/auth/change-password', body);
    expect(res.status).toBe(401);
    expect(res.body.error.code).toBe('UNAUTHORIZED');
  });

  it('rejects a malformed or forged token', async () => {
    const garbage = await post('/auth/change-password', body, 'not.a.jwt');
    expect(garbage.status).toBe(401);
    expect(garbage.body.error.code).toBe('INVALID_TOKEN');

    const header = Buffer.from('{"alg":"none","typ":"JWT"}').toString('base64url');
    const payload = Buffer.from(
      JSON.stringify({ sub: '1', iss: tokens.ISSUER, aud: tokens.AUDIENCE }),
    ).toString('base64url');
    const none = await post('/auth/change-password', body, `${header}.${payload}.`);
    expect(none.body.error.code).toBe('INVALID_TOKEN');
  });

  it('reports an expired token as TOKEN_EXPIRED', async () => {
    const { userId } = await createVerifiedUser();
    const past = Math.floor(Date.now() / 1000) - 3600;
    const token = sign({ sub: String(userId), iat: past, exp: past + 900 });
    const res = await post('/auth/change-password', body, token);
    expect(res.status).toBe(401);
    expect(res.body.error.code).toBe('TOKEN_EXPIRED');
  });

  it('rejects tokens of suspended and deleted users', async () => {
    const suspendedUser = await createVerifiedUser();
    const { accessToken } = await loginUser(suspendedUser);
    await pool.query("UPDATE users SET status = 'SUSPENDED' WHERE id = ?", [suspendedUser.userId]);
    const res = await post('/auth/change-password', body, accessToken);
    expect(res.status).toBe(403);
    expect(res.body.error.code).toBe('ACCOUNT_SUSPENDED');

    const deletedUser = await createVerifiedUser();
    const deletedSession = await loginUser(deletedUser);
    await pool.query('DELETE FROM users WHERE id = ?', [deletedUser.userId]);
    const gone = await post('/auth/change-password', body, deletedSession.accessToken);
    expect(gone.status).toBe(401);
  });
});

describe('POST /auth/refresh', () => {
  it('rotates: returns a new pair and the old refresh token stops working', async () => {
    const user = await createVerifiedUser();
    const first = await loginUser(user);

    const res = await post('/auth/refresh', { refreshToken: first.refreshToken });
    expect(res.status).toBe(200);
    const { accessToken, refreshToken } = res.body.data;
    expect(refreshToken).not.toBe(first.refreshToken);
    expect(tokens.verifyAccessToken(accessToken)).toEqual({ userId: user.userId });

    const next = await post('/auth/refresh', { refreshToken });
    expect(next.status).toBe(200);
  });

  it('detects reuse of a rotated token and revokes every session of that user', async () => {
    const user = await createVerifiedUser();
    const otherDevice = await loginUser(user);
    const session = await loginUser(user);
    const rotated = await post('/auth/refresh', { refreshToken: session.refreshToken });
    const current = rotated.body.data.refreshToken;

    const replay = await post('/auth/refresh', { refreshToken: session.refreshToken });
    expect(replay.status).toBe(401);
    expect(replay.body.error.code).toBe('REFRESH_TOKEN_REUSED');

    for (const token of [current, otherDevice.refreshToken]) {
      const res = await post('/auth/refresh', { refreshToken: token });
      expect(res.status).toBe(401);
    }
    const live = await queryOne(
      'SELECT COUNT(*) AS n FROM refresh_tokens WHERE user_id = ? AND revoked_at IS NULL',
      [user.userId],
    );
    expect(live.n).toBe(0);
  });

  it('lets only one of two concurrent refreshes with the same token succeed', async () => {
    const user = await createVerifiedUser();
    const { refreshToken } = await loginUser(user);
    const results = await Promise.all([
      post('/auth/refresh', { refreshToken }),
      post('/auth/refresh', { refreshToken }),
    ]);
    expect(results.map((r) => r.status).sort()).toEqual([200, 401]);
  });

  it('rejects expired, unknown and malformed tokens', async () => {
    const user = await createVerifiedUser();
    const { refreshToken } = await loginUser(user);
    await pool.query(
      'UPDATE refresh_tokens SET expires_at = CURRENT_TIMESTAMP(3) - INTERVAL 1 SECOND WHERE token_hash = ?',
      [tokens.hashRefreshToken(refreshToken)],
    );
    const expired = await post('/auth/refresh', { refreshToken });
    expect(expired.status).toBe(401);
    expect(expired.body.error.code).toBe('INVALID_REFRESH_TOKEN');

    const unknown = await post('/auth/refresh', { refreshToken: tokens.createRefreshToken() });
    expect(unknown.body.error.code).toBe('INVALID_REFRESH_TOKEN');

    const missing = await post('/auth/refresh', {});
    expect(missing.status).toBe(422);
  });

  it('refuses to refresh for a suspended account', async () => {
    const user = await createVerifiedUser();
    const { refreshToken } = await loginUser(user);
    await pool.query("UPDATE users SET status = 'SUSPENDED' WHERE id = ?", [user.userId]);
    const res = await post('/auth/refresh', { refreshToken });
    expect(res.status).toBe(403);
    expect(res.body.error.code).toBe('ACCOUNT_SUSPENDED');
  });
});

describe('POST /auth/logout', () => {
  it('revokes the refresh token and is idempotent', async () => {
    const user = await createVerifiedUser();
    const { refreshToken } = await loginUser(user);

    const res = await post('/auth/logout', { refreshToken });
    expect(res.status).toBe(204);
    expect(res.text).toBe('');

    const after = await post('/auth/refresh', { refreshToken });
    expect(after.status).toBe(401);

    const again = await post('/auth/logout', { refreshToken });
    expect(again.status).toBe(204);
  });

  it("does not treat a logged-out token as reuse, so the user's other sessions survive", async () => {
    const user = await createVerifiedUser();
    const phone = await loginUser(user);
    const tablet = await loginUser(user);
    await post('/auth/logout', { refreshToken: phone.refreshToken });

    const stale = await post('/auth/refresh', { refreshToken: phone.refreshToken });
    expect(stale.status).toBe(401);
    expect(stale.body.error.code).toBe('INVALID_REFRESH_TOKEN');

    const other = await post('/auth/refresh', { refreshToken: tablet.refreshToken });
    expect(other.status).toBe(200);
  });
});

describe('POST /auth/forgot-password and /auth/reset-password', () => {
  it('always answers 200 with the same body', async () => {
    const { email } = await createVerifiedUser();
    const known = await post('/auth/forgot-password', { email });
    const unknown = await post('/auth/forgot-password', { email: uniqueEmail('ghost') });
    expect(known.status).toBe(200);
    expect(known.body).toEqual(unknown.body);
  });

  it('resets the password with the emailed code and signs out every session', async () => {
    const user = await createVerifiedUser();
    const session = await loginUser(user);
    await post('/auth/forgot-password', { email: user.email });
    const code = lastOtpCode();
    const newPassword = 'Moonrise2027';

    const res = await post('/auth/reset-password', { email: user.email, otp: code, newPassword });
    expect(res.status).toBe(200);
    expect(res.body.data).toEqual({ passwordReset: true });

    const oldLogin = await post('/auth/login', { email: user.email, password: PASSWORD });
    expect(oldLogin.status).toBe(401);
    const newLogin = await post('/auth/login', { email: user.email, password: newPassword });
    expect(newLogin.status).toBe(200);

    const oldSession = await post('/auth/refresh', { refreshToken: session.refreshToken });
    expect(oldSession.status).toBe(401);

    const reuse = await post('/auth/reset-password', {
      email: user.email,
      otp: code,
      newPassword: 'Starlight2028',
    });
    expect(reuse.status).toBe(400);
    expect(reuse.body.error.code).toBe('INVALID_OTP');
  });

  it('rejects a wrong code and leaves the password unchanged', async () => {
    const user = await createVerifiedUser();
    await post('/auth/forgot-password', { email: user.email });
    const res = await post('/auth/reset-password', {
      email: user.email,
      otp: wrongCode(lastOtpCode()),
      newPassword: 'Moonrise2027',
    });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('INVALID_OTP');
    const login = await post('/auth/login', { email: user.email, password: PASSWORD });
    expect(login.status).toBe(200);
  });

  it('does not accept a verification code as a reset code', async () => {
    const { email, code } = await registerUser();
    const res = await post('/auth/reset-password', {
      email,
      otp: code,
      newPassword: 'Moonrise2027',
    });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('INVALID_OTP');
  });

  it('applies the password policy to the new password', async () => {
    const res = await post('/auth/reset-password', {
      email: uniqueEmail(),
      otp: '123456',
      newPassword: 'weak',
    });
    expect(res.status).toBe(422);
    expect(res.body.error.details.map((d) => d.path)).toContain('newPassword');
  });

  it('marks the email as verified, because the user received the code', async () => {
    const { email, userId } = await registerUser();
    await post('/auth/forgot-password', { email });
    const res = await post('/auth/reset-password', {
      email,
      otp: lastOtpCode(),
      newPassword: 'Moonrise2027',
    });
    expect(res.status).toBe(200);
    const row = await queryOne('SELECT email_verified FROM users WHERE id = ?', [userId]);
    expect(row.email_verified).toBe(1);
  });
});

describe('POST /auth/change-password', () => {
  it('changes the password, closes other sessions and returns a new pair', async () => {
    const user = await createVerifiedUser();
    const otherDevice = await loginUser(user);
    const session = await loginUser(user);
    const newPassword = 'Moonrise2027';

    const res = await post(
      '/auth/change-password',
      { currentPassword: PASSWORD, newPassword },
      session.accessToken,
    );
    expect(res.status).toBe(200);
    expect(tokens.verifyAccessToken(res.body.data.accessToken)).toEqual({ userId: user.userId });

    const other = await post('/auth/refresh', { refreshToken: otherDevice.refreshToken });
    expect(other.status).toBe(401);
    const fresh = await post('/auth/refresh', { refreshToken: res.body.data.refreshToken });
    expect(fresh.status).toBe(200);

    const login = await post('/auth/login', { email: user.email, password: newPassword });
    expect(login.status).toBe(200);
  });

  it('returns 400 WRONG_PASSWORD (not 401) for a wrong current password', async () => {
    const user = await createVerifiedUser();
    const { accessToken } = await loginUser(user);
    const res = await post(
      '/auth/change-password',
      { currentPassword: 'Wrong12345', newPassword: 'Moonrise2027' },
      accessToken,
    );
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('WRONG_PASSWORD');
  });

  it('rejects reusing the current password and weak new passwords', async () => {
    const user = await createVerifiedUser();
    const { accessToken } = await loginUser(user);
    const same = await post(
      '/auth/change-password',
      { currentPassword: PASSWORD, newPassword: PASSWORD },
      accessToken,
    );
    expect(same.status).toBe(422);
    expect(same.body.error.code).toBe('PASSWORD_UNCHANGED');

    const weak = await post(
      '/auth/change-password',
      { currentPassword: PASSWORD, newPassword: 'short' },
      accessToken,
    );
    expect(weak.status).toBe(422);
    expect(weak.body.error.code).toBe('VALIDATION_ERROR');
  });
});
