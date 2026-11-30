'use strict';

const { pool, closePool } = require('../src/config/db');
const { authed } = require('./helpers/auth');
const { makeUser, resetUsers, addPhoto } = require('./helpers/fixtures');

beforeEach(async () => {
  await resetUsers();
});

afterAll(async () => {
  await closePool();
});

async function connect(a, b) {
  await authed(a.token).post('/interactions').send({ toUserId: b.id, type: 'LIKE' });
  const res = await authed(b.token).post('/interactions').send({ toUserId: a.id, type: 'LIKE' });
  return res.body.data.connection.id;
}

async function addMessage(connectionId, senderId, body, { read = false, secondsAgo = 0 } = {}) {
  await pool.query(
    `INSERT INTO messages (connection_id, sender_id, body, read_at, created_at)
     VALUES (?, ?, ?, IF(?, CURRENT_TIMESTAMP(3), NULL), CURRENT_TIMESTAMP(3) - INTERVAL ? SECOND)`,
    [connectionId, senderId, body, read, secondsAgo],
  );
}

describe('GET /connections', () => {
  it('lists active connections with the other user, last message and unread count', async () => {
    const me = await makeUser({ displayName: 'Me' });
    const asha = await makeUser({ displayName: 'Asha', area: 'Pulchowk' });
    await addPhoto(asha.id, 1);
    const id = await connect(me, asha);

    const empty = await authed(me.token).get('/connections');
    expect(empty.status).toBe(200);
    expect(empty.body.data).toEqual([
      {
        id,
        intention: 'FRIENDS',
        status: 'ACTIVE',
        createdAt: expect.any(String),
        otherUser: {
          userId: asha.id,
          displayName: 'Asha',
          age: 25,
          intention: 'FRIENDS',
          areaLabel: 'Pulchowk, Lalitpur',
          photoUrl: expect.stringContaining('/uploads/'),
        },
        lastMessage: null,
        unreadCount: 0,
      },
    ]);

    await addMessage(id, asha.id, 'Hi!', { secondsAgo: 30 });
    await addMessage(id, me.id, 'Hello Asha', { secondsAgo: 20 });
    await addMessage(id, asha.id, 'Coffee this week?', { secondsAgo: 10 });
    await addMessage(id, asha.id, 'Already read', { read: true, secondsAgo: 5 });

    const res = await authed(me.token).get('/connections');
    expect(res.body.data[0].lastMessage).toMatchObject({ body: 'Already read', senderId: asha.id });
    expect(res.body.data[0].unreadCount).toBe(2);

    // Asha's side: my one message is unread for her
    const theirs = await authed(asha.token).get('/connections');
    expect(theirs.body.data[0].unreadCount).toBe(1);
    expect(theirs.body.data[0].otherUser.displayName).toBe('Me');
  });

  it('orders by latest activity and hides ended connections and suspended users', async () => {
    const me = await makeUser();
    const [a, b, c, d] = await Promise.all(Array.from({ length: 4 }, () => makeUser()));
    const idA = await connect(me, a);
    const idB = await connect(me, b);
    const idC = await connect(me, c);
    const idD = await connect(me, d);
    await addMessage(idA, a.id, 'newest', { secondsAgo: 0 });
    await pool.query("UPDATE connections SET status = 'UNMATCHED' WHERE id = ?", [idC]);
    await pool.query("UPDATE users SET status = 'SUSPENDED' WHERE id = ?", [d.id]);

    const res = await authed(me.token).get('/connections');
    expect(res.body.data.map((x) => x.id)).toEqual([idA, idB]);
    expect(res.body.data.map((x) => x.id)).not.toContain(idD);
  });
});

describe('GET /connections/:id', () => {
  it('returns photos, shared interests and icebreakers until someone writes', async () => {
    const me = await makeUser({ interests: ['Hiking', 'Music', 'Coffee'] });
    const other = await makeUser({ interests: ['Coffee', 'Dance', 'Music'] });
    await addPhoto(other.id, 1);
    await addPhoto(other.id, 2);
    const id = await connect(me, other);

    const res = await authed(me.token).get(`/connections/${id}`);
    expect(res.status).toBe(200);
    expect(res.body.data.otherUser.photos).toHaveLength(2);
    expect(res.body.data.sharedInterests.map((i) => i.name)).toEqual(['Coffee', 'Music']);
    expect(res.body.data.icebreakers).toHaveLength(3);
    expect(JSON.stringify(res.body)).not.toMatch(/email|latitude|password/i);

    await addMessage(id, me.id, 'Hi');
    const after = await authed(me.token).get(`/connections/${id}`);
    expect(after.body.data.icebreakers).toEqual([]);
  });

  it("is 404 for someone else's connection (IDOR) and for ended connections", async () => {
    const a = await makeUser();
    const b = await makeUser();
    const outsider = await makeUser();
    const id = await connect(a, b);

    const res = await authed(outsider.token).get(`/connections/${id}`);
    expect(res.status).toBe(404);
    expect(res.body.error.code).toBe('CONNECTION_NOT_FOUND');

    await pool.query("UPDATE connections SET status = 'BLOCKED' WHERE id = ?", [id]);
    expect((await authed(a.token).get(`/connections/${id}`)).status).toBe(404);
  });

  it('validates the id', async () => {
    const a = await makeUser();
    expect((await authed(a.token).get('/connections/abc')).status).toBe(422);
    expect((await authed(a.token).get('/connections/0')).status).toBe(422);
  });
});

describe('DELETE /connections/:id (unmatch)', () => {
  it('ends the connection for both sides, audits it, and is idempotent', async () => {
    const a = await makeUser();
    const b = await makeUser();
    const id = await connect(a, b);

    const res = await authed(a.token).delete(`/connections/${id}`);
    expect(res.status).toBe(204);
    const [rows] = await pool.query('SELECT status FROM connections WHERE id = ?', [id]);
    expect(rows[0].status).toBe('UNMATCHED');

    const [audit] = await pool.query(
      "SELECT actor_id FROM audit_log WHERE action = 'UNMATCH' AND entity = 'connection' AND entity_id = ?",
      [id],
    );
    expect(audit).toEqual([{ actor_id: a.id }]);

    expect((await authed(a.token).get('/connections')).body.data).toEqual([]);
    expect((await authed(b.token).get('/connections')).body.data).toEqual([]);
    expect((await authed(b.token).get(`/connections/${id}`)).status).toBe(404);

    // Neither sees the other in discovery again.
    expect((await authed(a.token).get('/discovery')).body.data).toEqual([]);
    expect((await authed(b.token).get('/discovery')).body.data).toEqual([]);

    expect((await authed(b.token).delete(`/connections/${id}`)).status).toBe(204);
    const [auditAfter] = await pool.query(
      "SELECT COUNT(*) AS n FROM audit_log WHERE action = 'UNMATCH' AND entity_id = ?",
      [id],
    );
    expect(auditAfter[0].n).toBe(1);
  });

  it('is 404 for an outsider and changes nothing', async () => {
    const a = await makeUser();
    const b = await makeUser();
    const outsider = await makeUser();
    const id = await connect(a, b);
    const res = await authed(outsider.token).delete(`/connections/${id}`);
    expect(res.status).toBe(404);
    const [rows] = await pool.query('SELECT status FROM connections WHERE id = ?', [id]);
    expect(rows[0].status).toBe('ACTIVE');
  });
});
