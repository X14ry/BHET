'use strict';

const path = require('path');
const { spawnSync } = require('child_process');
const { pool, closePool } = require('../src/config/db');
const tokens = require('../src/utils/tokens');
const { authed, post } = require('./helpers/auth');
const { makeUser, makeAdmin, resetUsers, connectedPair } = require('./helpers/fixtures');
const { startRealtimeServer, nextEvent } = require('./helpers/socket');

let rt;
beforeAll(async () => {
  rt = await startRealtimeServer();
});
beforeEach(async () => {
  await resetUsers();
});
afterEach(() => rt.disconnectAll());
afterAll(async () => {
  await rt.close();
  await closePool();
});

async function fileReport(reporter, reported, reason = 'HARASSMENT') {
  const res = await authed(reporter.token)
    .post('/safety/report')
    .send({ userId: reported.id, reason, details: 'Rude messages' });
  return res.body.data.id;
}

describe('access', () => {
  it('needs an admin role on every moderation route', async () => {
    const user = await makeUser();
    const calls = [
      (api) => api.get('/admin/reports'),
      (api) => api.patch('/admin/reports/1').send({ status: 'REVIEWING' }),
      (api) => api.post('/admin/users/1/suspend'),
      (api) => api.post('/admin/users/1/unsuspend'),
    ];
    for (const call of calls) {
      const res = await call(authed(user.token));
      expect(res.status).toBe(403);
      expect(res.body.error.code).toBe('ADMIN_ONLY');
      expect((await call(authed('nope'))).status).toBe(401);
    }
  });

  it('reads the role on every request, so a demoted admin loses access at once', async () => {
    const admin = await makeAdmin();
    expect((await authed(admin.token).get('/admin/reports')).status).toBe(200);
    await pool.query("UPDATE users SET role = 'USER' WHERE id = ?", [admin.id]);
    expect((await authed(admin.token).get('/admin/reports')).status).toBe(403);
  });
});

describe('reports queue', () => {
  it('lists reports newest first with both people, filters by status and pages', async () => {
    const admin = await makeAdmin();
    const reporter = await makeUser({ displayName: 'Asha' });
    const reported = await makeUser({ displayName: 'Spammer' });
    const ids = [];
    for (const reason of ['HARASSMENT', 'SCAM_SPAM', 'FAKE_PROFILE'])
      ids.push(await fileReport(reporter, reported, reason));

    const res = await authed(admin.token).get('/admin/reports?limit=2');
    expect(res.status).toBe(200);
    expect(res.body.data.map((r) => r.id)).toEqual([ids[2], ids[1]]);
    expect(res.body.data[0]).toMatchObject({
      reason: 'FAKE_PROFILE',
      details: 'Rude messages',
      status: 'OPEN',
      reporter: { userId: reporter.id, displayName: 'Asha' },
      reported: { userId: reported.id, displayName: 'Spammer', status: 'ACTIVE', totalReports: 3 },
    });
    expect(res.body.data[0].reported.email).toMatch(/@example\.test$/);
    const next = await authed(admin.token).get(
      `/admin/reports?limit=2&before=${res.body.meta.nextBefore}`,
    );
    expect(next.body.data.map((r) => r.id)).toEqual([ids[0]]);
    expect(next.body.meta.nextBefore).toBeNull();

    await authed(admin.token).patch(`/admin/reports/${ids[0]}`).send({ status: 'DISMISSED' });
    const open = await authed(admin.token).get('/admin/reports?status=OPEN');
    expect(open.body.data.map((r) => r.id)).toEqual([ids[2], ids[1]]);
    expect((await authed(admin.token).get('/admin/reports?status=LOST')).status).toBe(422);
  });

  it('updates a report status with reviewer and time, audited', async () => {
    const admin = await makeAdmin();
    const id = await fileReport(await makeUser(), await makeUser());
    const res = await authed(admin.token)
      .patch(`/admin/reports/${id}`)
      .send({ status: 'ACTIONED' });
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ id, status: 'ACTIONED', reviewedBy: admin.id });
    expect(res.body.data.reviewedAt).not.toBeNull();
    const [audit] = await pool.query(
      "SELECT actor_id FROM audit_log WHERE action = 'REPORT_STATUS' AND entity_id = ?",
      [id],
    );
    expect(audit).toEqual([{ actor_id: admin.id }]);

    expect(
      (await authed(admin.token).patch('/admin/reports/999999').send({ status: 'OPEN' })).status,
    ).toBe(404);
    expect(
      (await authed(admin.token).patch(`/admin/reports/${id}`).send({ status: 'CLOSED' })).status,
    ).toBe(422);
  });
});

describe('suspend and unsuspend', () => {
  it('locks the account out at once, ends sessions and sockets, and hides their chats', async () => {
    const admin = await makeAdmin();
    const { a: victim, b: offender, connectionId } = await connectedPair();
    // offender has a refresh token and a live socket
    await pool.query(
      'INSERT INTO refresh_tokens (user_id, token_hash, expires_at) VALUES (?, ?, CURRENT_TIMESTAMP(3) + INTERVAL 1 DAY)',
      [offender.id, tokens.hashRefreshToken('offender-refresh-token-1234567890')],
    );
    const offenderSocket = await rt.connect(offender.token);
    const victimSocket = await rt.connect(victim.token);
    const dropped = nextEvent(offenderSocket, 'disconnect');
    const removed = nextEvent(victimSocket, 'connection:removed');

    const res = await authed(admin.token).post(`/admin/users/${offender.id}/suspend`);
    expect(res.status).toBe(200);
    expect(res.body.data).toEqual({ userId: offender.id, status: 'SUSPENDED' });

    await dropped;
    expect(await removed).toEqual({ connectionId, reason: 'UNAVAILABLE' });
    expect((await authed(offender.token).get('/me')).body.error.code).toBe('ACCOUNT_SUSPENDED');
    const refresh = await post('/auth/refresh', {
      refreshToken: 'offender-refresh-token-1234567890',
    });
    expect(refresh.status).toBe(401);
    expect((await authed(victim.token).get('/connections')).body.data).toEqual([]);
    const [audit] = await pool.query(
      "SELECT actor_id FROM audit_log WHERE action = 'SUSPEND' AND entity_id = ?",
      [offender.id],
    );
    expect(audit).toEqual([{ actor_id: admin.id }]);

    // Reinstated: the connection is back
    const back = await authed(admin.token).post(`/admin/users/${offender.id}/unsuspend`);
    expect(back.body.data.status).toBe('ACTIVE');
    expect((await authed(victim.token).get('/connections')).body.data).toHaveLength(1);
    const [unsuspended] = await pool.query(
      "SELECT COUNT(*) AS n FROM audit_log WHERE action = 'UNSUSPEND'",
    );
    expect(unsuspended[0].n).toBe(1);
  });

  it('refuses to suspend admins, oneself and unknown users', async () => {
    const admin = await makeAdmin();
    const other = await makeAdmin({ displayName: 'Second moderator' });
    expect(
      (await authed(admin.token).post(`/admin/users/${other.id}/suspend`)).body.error.code,
    ).toBe('CANNOT_SUSPEND_ADMIN');
    expect(
      (await authed(admin.token).post(`/admin/users/${admin.id}/suspend`)).body.error.code,
    ).toBe('CANNOT_MODERATE_SELF');
    expect((await authed(admin.token).post('/admin/users/999999/suspend')).status).toBe(404);
  });
});

describe('npm run make-admin', () => {
  it('promotes and demotes an existing account', async () => {
    const user = await makeUser();
    const [[{ email }]] = await pool.query('SELECT email FROM users WHERE id = ?', [user.id]);
    const run = (...args) =>
      spawnSync(
        process.execPath,
        [path.join(__dirname, '..', 'scripts', 'make-admin.js'), ...args],
        {
          env: { ...process.env, NODE_ENV: 'test' },
          encoding: 'utf8',
        },
      );

    const promote = run(email.toUpperCase());
    expect(promote.status).toBe(0);
    expect(promote.stdout).toContain('is now ADMIN');
    expect((await authed(user.token).get('/admin/reports')).status).toBe(200);

    expect(run(email, '--revoke').status).toBe(0);
    expect((await authed(user.token).get('/admin/reports')).status).toBe(403);

    const missing = run('nobody@example.test');
    expect(missing.status).toBe(1);
    expect(missing.stderr).toContain('No account');
  });
});
