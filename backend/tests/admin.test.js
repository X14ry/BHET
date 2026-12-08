'use strict';

const path = require('path');
const { spawnSync } = require('child_process');
const request = require('supertest');
const app = require('../src/app');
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
      (api) => api.get('/admin/summary'),
      (api) => api.get('/admin/users'),
      (api) => api.get('/admin/verifications'),
      (api) => api.get('/admin/revenue'),
      (api) => api.get('/admin/payments'),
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

describe('web admin panel support', () => {
  const pendingVerification = async (user) => {
    await authed(user.token).post('/me/verification/steps/selfie');
    await authed(user.token).post('/me/verification/steps/id-document');
    await authed(user.token).post('/me/verification/submit');
  };

  it('serves the panel at /admin, never cached, with the usual security headers', async () => {
    const page = await request(app).get('/admin/');
    expect(page.status).toBe(200);
    expect(page.headers['content-type']).toMatch(/text\/html/);
    expect(page.headers['cache-control']).toBe('no-store');
    expect(page.headers['content-security-policy']).toContain("script-src 'self'");
    expect(page.headers['content-security-policy']).not.toContain('upgrade-insecure-requests');
    // The React build (admin-web → npm run build) with its script and styles.
    expect(page.text).toContain('<div id="root">');
    const assets = [...page.text.matchAll(/\/admin\/(assets\/[^"]+\.(?:js|css))/g)].map(
      (m) => m[1],
    );
    expect(assets.length).toBeGreaterThanOrEqual(2);
    for (const asset of assets) {
      expect((await request(app).get(`/admin/${asset}`)).status).toBe(200);
    }
    expect((await request(app).get('/admin/.env')).status).not.toBe(200);
  });

  it('summarises the queues', async () => {
    const admin = await makeAdmin();
    const reporter = await makeUser();
    const reported = await makeUser();
    await fileReport(reporter, reported);
    await pendingVerification(reporter);
    await makeUser({ status: 'SUSPENDED' });

    const res = await authed(admin.token).get('/admin/summary');
    expect(res.status).toBe(200);
    expect(res.headers['cache-control']).toBe('no-store');
    expect(res.body.data).toEqual({
      reports: { open: 1, reviewing: 0 },
      pendingVerifications: 1,
      users: { active: 3, suspended: 1 },
      revenue: { receivedNpr: 0 },
    });
  });

  it('searches users by email, name or id, filters by status and pages', async () => {
    const admin = await makeAdmin();
    const maya = await makeUser({ displayName: 'Maya Chen' });
    const sita = await makeUser({ displayName: 'Sita', status: 'SUSPENDED' });
    await fileReport(maya, sita);

    const byName = await authed(admin.token).get('/admin/users?q=maya');
    expect(byName.status).toBe(200);
    expect(byName.body.data).toHaveLength(1);
    expect(byName.body.data[0]).toMatchObject({
      userId: maya.id,
      displayName: 'Maya Chen',
      role: 'USER',
      status: 'ACTIVE',
      emailVerified: true,
      verification: 'NOT_STARTED',
      totalReports: 0,
    });

    const byId = await authed(admin.token).get(`/admin/users?q=${sita.id}`);
    expect(byId.body.data.map((u) => u.userId)).toEqual([sita.id]);
    expect(byId.body.data[0]).toMatchObject({ status: 'SUSPENDED', totalReports: 1 });

    const suspended = await authed(admin.token).get('/admin/users?status=SUSPENDED');
    expect(suspended.body.data.map((u) => u.userId)).toEqual([sita.id]);

    // `%` and `_` are searched for literally, not as wildcards.
    expect((await authed(admin.token).get('/admin/users?q=%25')).body.data).toEqual([]);

    const first = await authed(admin.token).get('/admin/users?limit=2');
    expect(first.body.data.map((u) => u.userId)).toEqual([sita.id, maya.id]);
    const next = await authed(admin.token).get(
      `/admin/users?limit=2&before=${first.body.meta.nextBefore}`,
    );
    expect(next.body.data.map((u) => u.userId)).toEqual([admin.id]);
    expect(next.body.meta.nextBefore).toBeNull();

    const bad = await authed(admin.token).get('/admin/users?status=DELETED');
    expect(bad.status).toBe(422);
  });

  it('lists the verification queue oldest first, then the reviewed ones', async () => {
    const admin = await makeAdmin();
    const first = await makeUser({ displayName: 'First' });
    const second = await makeUser({ displayName: 'Second' });
    await pendingVerification(first);
    await pendingVerification(second);

    const queue = await authed(admin.token).get('/admin/verifications');
    expect(queue.status).toBe(200);
    expect(queue.body.data.map((v) => v.userId)).toEqual([first.id, second.id]);
    expect(queue.body.data[0]).toMatchObject({
      displayName: 'First',
      status: 'PENDING',
      selfieDone: true,
      idDocumentDone: true,
      userStatus: 'ACTIVE',
      reviewedAt: null,
    });

    await authed(admin.token)
      .patch(`/admin/users/${first.id}/verification`)
      .send({ status: 'VERIFIED' });
    const pending = await authed(admin.token).get('/admin/verifications?status=PENDING');
    expect(pending.body.data.map((v) => v.userId)).toEqual([second.id]);
    const verified = await authed(admin.token).get('/admin/verifications?status=VERIFIED');
    expect(verified.body.data.map((v) => v.userId)).toEqual([first.id]);
  });
});

describe('money: revenue and who paid for what', () => {
  async function activity(title) {
    const [[row]] = await pool.query('SELECT id, price_npr FROM activities WHERE title = ?', [
      title,
    ]);
    const { sessions } = (await authed((await makeUser()).token).get(`/activities/${row.id}`)).body
      .data;
    // A session more than a day away, so a booking can still be cancelled.
    const later = sessions.find((s) => Date.parse(s.startsAt) - Date.now() > 25 * 3_600_000);
    return { id: row.id, priceNpr: row.price_npr, startsAt: later.startsAt };
  }

  const bookingBody = (startsAt, method) => ({
    startsAt,
    attendeeName: 'Guest',
    consent: true,
    method,
  });

  /**
   * Asha pays for Museum morning with eSewa; Bibek tops up 600 by eSewa,
   * pays Board games (500) from the wallet and cancels it (refund to the
   * wallet). A top-up Asha never finished stays PENDING.
   */
  async function scenario() {
    const admin = await makeAdmin();
    const asha = await makeUser({ displayName: 'Asha' });
    const bibek = await makeUser({ displayName: 'Bibek' });
    const museum = await activity('Museum morning');
    const games = await activity('Board games and momo');

    const booked = (
      await authed(asha.token)
        .post(`/activities/${museum.id}/bookings`)
        .send(bookingBody(museum.startsAt, 'ESEWA'))
    ).body.data.booking;
    await authed(asha.token).post(`/me/payments/${booked.payment.id}/simulate`);
    await authed(asha.token).post('/me/wallet/top-up').send({ amountNpr: 300 });

    const top = (await authed(bibek.token).post('/me/wallet/top-up').send({ amountNpr: 600 })).body
      .data.payment;
    await authed(bibek.token).post(`/me/payments/${top.id}/simulate`);
    const gamesBooking = (
      await authed(bibek.token)
        .post(`/activities/${games.id}/bookings`)
        .send(bookingBody(games.startsAt, 'WALLET'))
    ).body.data.booking;
    expect(gamesBooking.status).toBe('CONFIRMED');
    await authed(bibek.token).post(`/me/bookings/${gamesBooking.id}/cancel`);
    return { admin, asha, bibek, museum, games, booked, gamesBooking };
  }

  it('totals the money that came in, what was spent on activities and what wallets hold', async () => {
    const { admin, museum, games } = await scenario();
    expect(games.priceNpr).toBe(500);
    const res = await authed(admin.token).get('/admin/revenue');
    expect(res.status).toBe(200);
    expect(res.headers['cache-control']).toBe('no-store');
    const data = res.body.data;
    expect(data.range).toEqual({ from: null, to: null });
    expect(data.received).toEqual({
      totalNpr: museum.priceNpr + 600,
      count: 2,
      bookingsNpr: museum.priceNpr,
      topUpsNpr: 600,
      simulatedNpr: museum.priceNpr + 600,
    });
    expect(data.events).toEqual({
      paidBookings: 2,
      grossNpr: museum.priceNpr + 500,
      fromWalletNpr: 500,
      refundedNpr: 500,
      netNpr: museum.priceNpr,
    });
    expect(data.walletHeldNpr).toBe(600);
    // All time, everything that came in was either spent on activities or is still in a wallet.
    expect(data.received.totalNpr).toBe(data.events.netNpr + data.walletHeldNpr);

    const byTitle = Object.fromEntries(data.byActivity.map((a) => [a.title, a]));
    expect(byTitle['Museum morning']).toMatchObject({
      activityId: museum.id,
      paidBookings: 1,
      payers: 1,
      grossNpr: museum.priceNpr,
      refundedNpr: 0,
      netNpr: museum.priceNpr,
    });
    expect(byTitle['Board games and momo']).toMatchObject({
      paidBookings: 1,
      payers: 1,
      grossNpr: 500,
      refundedNpr: 500,
      netNpr: 0,
    });
    // Every activity is listed, the best seller first.
    const [[{ total }]] = await pool.query('SELECT COUNT(*) AS total FROM activities');
    expect(data.byActivity).toHaveLength(total);
    expect(data.byActivity[0].title).toBe('Museum morning');

    const summary = await authed(admin.token).get('/admin/summary');
    expect(summary.body.data.revenue).toEqual({ receivedNpr: museum.priceNpr + 600 });
  });

  it('limits the totals to a date range (wallets still show what they hold now)', async () => {
    const { admin } = await scenario();
    const future = new Date(Date.now() + 3_600_000).toISOString();
    const later = await authed(admin.token).get(`/admin/revenue?from=${future}`);
    expect(later.status).toBe(200);
    expect(later.body.data.range.from).toBe(future);
    expect(later.body.data.received.totalNpr).toBe(0);
    expect(later.body.data.events).toMatchObject({ grossNpr: 0, refundedNpr: 0 });
    expect(later.body.data.walletHeldNpr).toBe(600);
    expect(later.body.data.byActivity.every((a) => a.grossNpr === 0)).toBe(true);

    const past = new Date(Date.now() - 3_600_000).toISOString();
    const recent = await authed(admin.token).get(`/admin/revenue?from=${past}&to=${future}`);
    expect(recent.body.data.received.count).toBe(2);

    for (const query of ['from=yesterday', `from=${future}&to=${past}`, 'extra=1']) {
      const bad = await authed(admin.token).get(`/admin/revenue?${query}`);
      expect(bad.status).toBe(422);
    }
  });

  it('lists who paid how much for which activity, newest first, with filters and paging', async () => {
    const { admin, asha, bibek, museum, games, booked, gamesBooking } = await scenario();
    const all = await authed(admin.token).get('/admin/payments');
    expect(all.status).toBe(200);
    expect(all.body.data.map((p) => `${p.purpose} ${p.method} ${p.status}`)).toEqual([
      'BOOKING WALLET COMPLETE',
      'TOP_UP ESEWA COMPLETE',
      'TOP_UP ESEWA PENDING',
      'BOOKING ESEWA COMPLETE',
    ]);

    const complete = await authed(admin.token).get('/admin/payments?status=COMPLETE&limit=2');
    expect(complete.body.data).toHaveLength(2);
    expect(complete.body.meta.nextBefore).toBe(complete.body.data[1].id);
    expect(complete.body.data[0]).toMatchObject({
      purpose: 'BOOKING',
      method: 'WALLET',
      amountNpr: 500,
      simulated: false,
      user: { userId: bibek.id, displayName: 'Bibek', status: 'ACTIVE' },
      booking: {
        id: gamesBooking.id,
        reference: gamesBooking.reference,
        status: 'CANCELLED',
        attendeeName: 'Guest',
        refundedNpr: 500,
      },
      activity: { id: games.id, title: 'Board games and momo' },
    });
    const next = await authed(admin.token).get(
      `/admin/payments?status=COMPLETE&limit=2&before=${complete.body.meta.nextBefore}`,
    );
    expect(next.body.data.map((p) => p.activity?.title ?? null)).toEqual(['Museum morning']);
    expect(next.body.data[0]).toMatchObject({
      amountNpr: museum.priceNpr,
      simulated: true,
      providerRef: 'SIMULATED',
      user: { userId: asha.id, displayName: 'Asha' },
      booking: { id: booked.id, status: 'CONFIRMED', refundedNpr: 0 },
    });
    expect(next.body.meta.nextBefore).toBeNull();

    const ids = async (query) =>
      (await authed(admin.token).get(`/admin/payments?${query}`)).body.data.map(
        (p) => `${p.user.displayName} ${p.purpose} ${p.amountNpr}`,
      );
    expect(await ids(`activityId=${museum.id}`)).toEqual([`Asha BOOKING ${museum.priceNpr}`]);
    expect(await ids('q=bibek&purpose=TOP_UP')).toEqual(['Bibek TOP_UP 600']);
    expect(await ids(`q=${asha.id}&status=PENDING`)).toEqual(['Asha TOP_UP 300']);
    expect(await ids(`q=${gamesBooking.reference.toLowerCase()}`)).toEqual(['Bibek BOOKING 500']);
    expect(await ids('method=WALLET')).toEqual(['Bibek BOOKING 500']);
    expect(await ids(`from=${new Date(Date.now() + 60_000).toISOString()}`)).toEqual([]);
    expect((await authed(admin.token).get('/admin/payments?status=PAID')).status).toBe(422);
  });
});

describe('npm run create-admin', () => {
  const run = (...args) =>
    spawnSync(
      process.execPath,
      [path.join(__dirname, '..', 'scripts', 'create-admin.js'), ...args],
      {
        env: { ...process.env, NODE_ENV: 'test' },
        encoding: 'utf8',
      },
    );
  const login = (email, password) => post('/auth/login', { email, password });

  it('creates a moderator-only account that can sign in, with no profile', async () => {
    const created = run('Panel.Admin@Example.test');
    expect(created.status).toBe(0);
    expect(created.stdout).toContain('Moderator account created.');
    const password = created.stdout.match(/Password: (\S+)/)[1];
    expect(password).toMatch(/^[A-Za-z]{6}-\d{3}-[A-Za-z0-9]{5}$/);

    const res = await login('panel.admin@example.test', password);
    expect(res.status).toBe(200);
    expect(res.body.data.user).toMatchObject({ role: 'ADMIN', emailVerified: true });
    expect(res.body.data.profileComplete).toBe(false);
    const summary = await authed(res.body.data.accessToken).get('/admin/summary');
    expect(summary.status).toBe(200);
  });

  it('sets a new password on an existing account and ends its sessions', async () => {
    expect(run('panel@example.test', '--password', 'FirstPass2026').status).toBe(0);
    const first = await login('panel@example.test', 'FirstPass2026');
    expect(first.status).toBe(200);

    const updated = run('panel@example.test', '--password', 'SecondPass2026');
    expect(updated.status).toBe(0);
    expect(updated.stdout).toContain('updated (new password)');
    expect(updated.stdout).not.toContain('SecondPass2026');
    expect((await login('panel@example.test', 'FirstPass2026')).status).toBe(401);
    expect((await login('panel@example.test', 'SecondPass2026')).status).toBe(200);
    const refresh = await post('/auth/refresh', { refreshToken: first.body.data.refreshToken });
    expect(refresh.status).toBe(401);
  });

  it('refuses a weak password or a missing email', async () => {
    const weak = run('weak@example.test', '--password', 'short');
    expect(weak.status).toBe(1);
    expect(weak.stderr).toContain('at least 8 characters');
    expect(run().status).toBe(1);
    const [[{ n }]] = await pool.query(
      "SELECT COUNT(*) AS n FROM users WHERE email = 'weak@example.test'",
    );
    expect(n).toBe(0);
  });
});
