'use strict';

const { pool, closePool } = require('../src/config/db');
const { authed } = require('./helpers/auth');
const { makeUser, resetUsers, block } = require('./helpers/fixtures');
const { connectionIntention } = require('../src/modules/interactions/service');

beforeEach(async () => {
  await resetUsers();
});

afterAll(async () => {
  await closePool();
});

const interact = (actor, toUserId, type) =>
  authed(actor.token).post('/interactions').send({ toUserId, type });

async function connectionRows(a, b) {
  const [rows] = await pool.query(
    'SELECT id, user_a_id, user_b_id, intention, status FROM connections WHERE user_a_id = ? AND user_b_id = ?',
    [Math.min(a, b), Math.max(a, b)],
  );
  return rows;
}

describe('POST /interactions: matching', () => {
  it('a one-sided LIKE does not match; the reverse LIKE creates exactly one connection', async () => {
    const asha = await makeUser({ displayName: 'Asha', interests: ['Hiking', 'Music', 'Coffee'] });
    const bibek = await makeUser({ displayName: 'Bibek', interests: ['Hiking', 'Music', 'Dance'] });

    const first = await interact(asha, bibek.id, 'LIKE');
    expect(first.status).toBe(200);
    expect(first.body.data).toEqual({ matched: false });

    const second = await interact(bibek, asha.id, 'LIKE');
    expect(second.status).toBe(200);
    expect(second.body.data.matched).toBe(true);
    expect(second.body.data.connection).toEqual({
      id: expect.any(Number),
      intention: 'FRIENDS',
      status: 'ACTIVE',
      createdAt: expect.any(String),
      otherUser: {
        userId: asha.id,
        displayName: 'Asha',
        age: 25,
        intention: 'FRIENDS',
        areaLabel: 'Jawalakhel, Lalitpur',
        photos: [],
      },
      sharedInterests: [
        { id: expect.any(Number), name: 'Hiking' },
        { id: expect.any(Number), name: 'Music' },
      ],
      icebreakers: expect.any(Array),
    });
    expect(second.body.data.connection.icebreakers).toHaveLength(3);

    const rows = await connectionRows(asha.id, bibek.id);
    expect(rows).toHaveLength(1);
    expect(rows[0].user_a_id).toBeLessThan(rows[0].user_b_id);
  });

  it('stores FRIENDS when the two intentions differ', async () => {
    expect(connectionIntention('DATING', 'DATING')).toBe('DATING');
    expect(connectionIntention('FRIENDS', 'DATING')).toBe('FRIENDS');

    const friend = await makeUser({ intention: 'FRIENDS', prefs: { intentionFilter: 'ANY' } });
    const dater = await makeUser({ intention: 'DATING', prefs: { intentionFilter: 'ANY' } });
    await interact(friend, dater.id, 'LIKE');
    const res = await interact(dater, friend.id, 'LIKE');
    expect(res.body.data.connection.intention).toBe('FRIENDS');
  });

  it('is race-safe: simultaneous mutual likes create one connection and report one match', async () => {
    const pairs = await Promise.all(
      Array.from({ length: 6 }, async () => [await makeUser(), await makeUser()]),
    );
    const results = await Promise.all(
      pairs.map(async ([a, b]) => {
        const [ra, rb] = await Promise.all([interact(a, b.id, 'LIKE'), interact(b, a.id, 'LIKE')]);
        return { a, b, ra, rb };
      }),
    );
    for (const { a, b, ra, rb } of results) {
      expect([ra.status, rb.status]).toEqual([200, 200]);
      const matches = [ra.body.data.matched, rb.body.data.matched].filter(Boolean);
      expect(matches).toHaveLength(1);
      expect(await connectionRows(a.id, b.id)).toHaveLength(1);
    }
  });

  it('repeating a LIKE is idempotent and still reports the match', async () => {
    const a = await makeUser();
    const b = await makeUser();
    await interact(a, b.id, 'LIKE');
    await interact(b, a.id, 'LIKE');
    const again = await interact(a, b.id, 'LIKE');
    expect(again.status).toBe(200);
    expect(again.body.data.matched).toBe(true);
    expect(await connectionRows(a.id, b.id)).toHaveLength(1);
  });

  it('PASS and HIDE never match', async () => {
    const a = await makeUser();
    const b = await makeUser();
    await interact(b, a.id, 'LIKE');
    expect((await interact(a, b.id, 'PASS')).body.data).toEqual({ matched: false });
    expect(await connectionRows(a.id, b.id)).toHaveLength(0);
  });
});

describe('POST /interactions: changing your mind', () => {
  it('LIKE after PASS (or the reverse) is a 409', async () => {
    const a = await makeUser();
    const b = await makeUser();
    const c = await makeUser();
    await interact(a, b.id, 'PASS');
    const res = await interact(a, b.id, 'LIKE');
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('ALREADY_INTERACTED');

    await interact(a, c.id, 'LIKE');
    expect((await interact(a, c.id, 'PASS')).status).toBe(409);
  });

  it('HIDE always works and unmatches an active connection (audited)', async () => {
    const a = await makeUser();
    const b = await makeUser();
    await interact(a, b.id, 'LIKE');
    const match = await interact(b, a.id, 'LIKE');
    const connectionId = match.body.data.connection.id;

    const hide = await interact(a, b.id, 'HIDE');
    expect(hide.status).toBe(200);
    expect(hide.body.data).toEqual({ matched: false });

    const [rows] = await pool.query('SELECT status FROM connections WHERE id = ?', [connectionId]);
    expect(rows[0].status).toBe('UNMATCHED');
    const [audit] = await pool.query(
      "SELECT actor_id, entity FROM audit_log WHERE action = 'UNMATCH' AND entity_id = ?",
      [connectionId],
    );
    expect(audit).toEqual([{ actor_id: a.id, entity: 'connection' }]);

    const [interaction] = await pool.query(
      'SELECT type FROM interactions WHERE from_user_id = ? AND to_user_id = ?',
      [a.id, b.id],
    );
    expect(interaction[0].type).toBe('HIDE');
  });

  it('HIDE works even before the hider finished their profile', async () => {
    const incomplete = await makeUser({ complete: false });
    const other = await makeUser();
    expect((await interact(incomplete, other.id, 'HIDE')).status).toBe(200);
    expect((await interact(incomplete, other.id, 'LIKE')).body.error.code).toBe(
      'PROFILE_INCOMPLETE',
    );
  });
});

describe('POST /interactions: who can be liked', () => {
  it('rejects yourself', async () => {
    const a = await makeUser();
    const res = await interact(a, a.id, 'LIKE');
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('CANNOT_INTERACT_WITH_SELF');
  });

  it('answers 404 alike for missing, suspended, incomplete and blocked users', async () => {
    const a = await makeUser();
    const suspended = await makeUser({ status: 'SUSPENDED' });
    const incomplete = await makeUser({ complete: false });
    const blockedByA = await makeUser();
    const blockedA = await makeUser();
    await block(a.id, blockedByA.id);
    await block(blockedA.id, a.id);

    for (const target of [999999, suspended.id, incomplete.id, blockedByA.id, blockedA.id]) {
      const res = await interact(a, target, 'LIKE');
      expect(res.status).toBe(404);
      expect(res.body.error).toEqual({ code: 'USER_NOT_FOUND', message: 'User not found' });
    }
  });

  it('validates the body', async () => {
    const a = await makeUser();
    for (const body of [
      { toUserId: '5', type: 'LIKE' },
      { toUserId: 5, type: 'SUPERLIKE' },
      { toUserId: 5 },
      { toUserId: 5, type: 'LIKE', extra: true },
    ]) {
      const res = await authed(a.token).post('/interactions').send(body);
      expect(res.status).toBe(422);
    }
  });
});

describe('POST /interactions: daily like limit', () => {
  async function seedLikes(fromUserId, count, hoursAgo) {
    const targets = [];
    for (let i = 0; i < count; i += 1) {
      targets.push([`liked.${fromUserId}.${hoursAgo}.${i}@example.test`, 'x', '1995-01-01']);
    }
    await pool.query('INSERT INTO users (email, password_hash, date_of_birth) VALUES ?', [targets]);
    await pool.query(
      `INSERT INTO interactions (from_user_id, to_user_id, type, created_at)
       SELECT ?, id, 'LIKE', CURRENT_TIMESTAMP(3) - INTERVAL ? HOUR FROM users WHERE email LIKE ?`,
      [fromUserId, hoursAgo, `liked.${fromUserId}.${hoursAgo}.%`],
    );
  }

  it('allows 100 likes per rolling 24 hours, then 429; PASS still works', async () => {
    const a = await makeUser();
    const b = await makeUser();
    const c = await makeUser();
    await seedLikes(a.id, 100, 1);
    const res = await interact(a, b.id, 'LIKE');
    expect(res.status).toBe(429);
    expect(res.body.error.code).toBe('LIKE_LIMIT_REACHED');
    expect((await interact(a, c.id, 'PASS')).status).toBe(200);
  });

  it('does not count likes older than 24 hours', async () => {
    const a = await makeUser();
    const b = await makeUser();
    await seedLikes(a.id, 100, 25);
    expect((await interact(a, b.id, 'LIKE')).status).toBe(200);
  });
});
