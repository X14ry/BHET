'use strict';

const { pool, closePool } = require('../src/config/db');
const { authed } = require('./helpers/auth');
const {
  makeUser,
  resetUsers,
  connectedPair,
  venueId,
  hoursFromNow,
} = require('./helpers/fixtures');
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

const blockUser = (actor, userId) => authed(actor.token).post('/safety/block').send({ userId });
const report = (actor, body) => authed(actor.token).post('/safety/report').send(body);
const audit = async (action, entityId) => {
  const [rows] = await pool.query(
    'SELECT actor_id, entity FROM audit_log WHERE action = ? AND entity_id = ?',
    [action, entityId],
  );
  return rows;
};

describe('POST /safety/block', () => {
  it('ends the connection, cancels plans, hides both people everywhere, and is audited', async () => {
    const { a, b, connectionId } = await connectedPair();
    const plan = await authed(a.token)
      .post(`/connections/${connectionId}/meetups`)
      .send({ venueId: await venueId(), scheduledAt: hoursFromNow(24) });

    const res = await blockUser(a, b.id);
    expect(res.status).toBe(200);
    expect(res.body.data).toEqual({ userId: b.id, blocked: true });

    const [[connection]] = await pool.query('SELECT status FROM connections WHERE id = ?', [
      connectionId,
    ]);
    expect(connection.status).toBe('BLOCKED');
    const [[meetup]] = await pool.query('SELECT status FROM meetup_plans WHERE id = ?', [
      plan.body.data.id,
    ]);
    expect(meetup.status).toBe('CANCELLED');
    expect(await audit('BLOCK', b.id)).toEqual([{ actor_id: a.id, entity: 'user' }]);

    // Neither can reach the other any more
    for (const [from, to] of [
      [a, b],
      [b, a],
    ]) {
      expect((await authed(from.token).get('/connections')).body.data).toEqual([]);
      expect((await authed(from.token).get(`/connections/${connectionId}`)).status).toBe(404);
      const msg = await authed(from.token)
        .post(`/connections/${connectionId}/messages`)
        .send({ body: 'hi' });
      expect(msg.status).toBe(404);
      const like = await authed(from.token)
        .post('/interactions')
        .send({ toUserId: to.id, type: 'LIKE' });
      expect(like.status).toBe(404);
    }
  });

  it('removes them from discovery in both directions', async () => {
    const a = await makeUser();
    const b = await makeUser();
    expect((await authed(a.token).get('/discovery')).body.data.map((c) => c.userId)).toEqual([
      b.id,
    ]);
    await blockUser(b, a.id);
    expect((await authed(a.token).get('/discovery')).body.data).toEqual([]);
    expect((await authed(b.token).get('/discovery')).body.data).toEqual([]);
  });

  it("tells the blocker 'BLOCKED' but the blocked person only that the chat ended", async () => {
    const { a, b, connectionId } = await connectedPair();
    const aSocket = await rt.connect(a.token);
    const bSocket = await rt.connect(b.token);
    const atA = nextEvent(aSocket, 'connection:removed');
    const atB = nextEvent(bSocket, 'connection:removed');
    await blockUser(a, b.id);
    expect(await atA).toEqual({ connectionId, reason: 'BLOCKED' });
    expect(await atB).toEqual({ connectionId, reason: 'UNMATCHED' });
  });

  it('is idempotent and validated', async () => {
    const a = await makeUser();
    const b = await makeUser();
    await blockUser(a, b.id);
    expect((await blockUser(a, b.id)).status).toBe(200);
    expect(await audit('BLOCK', b.id)).toHaveLength(1);

    expect((await blockUser(a, a.id)).body.error.code).toBe('CANNOT_BLOCK_SELF');
    expect((await blockUser(a, 999999)).status).toBe(404);
    expect((await authed(a.token).post('/safety/block').send({ userId: 'x' })).status).toBe(422);
  });
});

describe('blocked list and unblock', () => {
  it('lists who I blocked, and unblocking keeps the old connection ended', async () => {
    const { a, b, connectionId } = await connectedPair();
    await blockUser(a, b.id);
    const list = await authed(a.token).get('/safety/blocks');
    expect(list.body.data).toEqual([
      { userId: b.id, displayName: 'Bibek', blockedAt: expect.any(String) },
    ]);
    expect((await authed(b.token).get('/safety/blocks')).body.data).toEqual([]);

    const res = await authed(a.token).delete(`/safety/block/${b.id}`);
    expect(res.status).toBe(204);
    expect((await authed(a.token).get('/safety/blocks')).body.data).toEqual([]);
    expect(await audit('UNBLOCK', b.id)).toEqual([{ actor_id: a.id, entity: 'user' }]);
    const [[connection]] = await pool.query('SELECT status FROM connections WHERE id = ?', [
      connectionId,
    ]);
    expect(connection.status).toBe('BLOCKED');

    expect((await authed(a.token).delete(`/safety/block/${b.id}`)).status).toBe(204); // idempotent
    expect(await audit('UNBLOCK', b.id)).toHaveLength(1);
  });
});

describe('POST /safety/report', () => {
  it('files a report for moderators, cleaned and audited', async () => {
    const { a, b, connectionId } = await connectedPair();
    const res = await report(a, {
      userId: b.id,
      connectionId,
      reason: 'LOCATION_PRESSURE',
      details: `  Kept asking where I live.${String.fromCharCode(0)}  `,
    });
    expect(res.status).toBe(201);
    expect(res.body.data).toEqual({ id: expect.any(Number), status: 'OPEN', blocked: false });

    const [[row]] = await pool.query('SELECT * FROM reports WHERE id = ?', [res.body.data.id]);
    expect(row).toMatchObject({
      reporter_id: a.id,
      reported_id: b.id,
      connection_id: connectionId,
      reason: 'LOCATION_PRESSURE',
      details: 'Kept asking where I live.',
      status: 'OPEN',
    });
    expect(await audit('REPORT', res.body.data.id)).toEqual([{ actor_id: a.id, entity: 'report' }]);
    // A report alone doesn't end the connection
    expect((await authed(a.token).get('/connections')).body.data).toHaveLength(1);
  });

  it('can also block in the same step', async () => {
    const { a, b, connectionId } = await connectedPair();
    const res = await report(a, { userId: b.id, reason: 'HARASSMENT', alsoBlock: true });
    expect(res.body.data.blocked).toBe(true);
    const [[connection]] = await pool.query('SELECT status FROM connections WHERE id = ?', [
      connectionId,
    ]);
    expect(connection.status).toBe('BLOCKED');
  });

  it('works without any connection (e.g. from a discovery card)', async () => {
    const a = await makeUser();
    const b = await makeUser();
    expect((await report(a, { userId: b.id, reason: 'FAKE_PROFILE' })).status).toBe(201);
  });

  it('validates reason, connection, self and target', async () => {
    const { a, b } = await connectedPair();
    const other = await connectedPair();
    expect((await report(a, { userId: b.id, reason: 'RUDE' })).status).toBe(422);
    const wrongChat = await report(a, {
      userId: b.id,
      reason: 'OTHER',
      connectionId: other.connectionId,
    });
    expect(wrongChat.status).toBe(422);
    expect(wrongChat.body.error.code).toBe('INVALID_CONNECTION');
    expect((await report(a, { userId: a.id, reason: 'OTHER' })).body.error.code).toBe(
      'CANNOT_REPORT_SELF',
    );
    expect((await report(a, { userId: 999999, reason: 'OTHER' })).status).toBe(404);
    expect(
      (await report(a, { userId: b.id, reason: 'OTHER', details: 'x'.repeat(1001) })).status,
    ).toBe(422);
  });

  it('allows 5 reports per hour per user', async () => {
    const a = await makeUser();
    const targets = await Promise.all(Array.from({ length: 6 }, () => makeUser()));
    const statuses = [];
    for (const t of targets)
      statuses.push((await report(a, { userId: t.id, reason: 'SCAM_SPAM' })).status);
    expect(statuses).toEqual([201, 201, 201, 201, 201, 429]);

    await pool.query(
      'UPDATE reports SET created_at = CURRENT_TIMESTAMP(3) - INTERVAL 2 HOUR WHERE reporter_id = ?',
      [a.id],
    );
    expect((await report(a, { userId: targets[5].id, reason: 'SCAM_SPAM' })).status).toBe(201);
  });
});
