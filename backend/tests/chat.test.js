'use strict';

const { pool, closePool } = require('../src/config/db');
const { authed } = require('./helpers/auth');
const { makeUser, resetUsers, block } = require('./helpers/fixtures');

beforeEach(async () => {
  await resetUsers();
});

afterAll(async () => {
  await closePool();
});

/** Two connected users: `{ a, b, connectionId }`. */
async function connectedPair(options = {}) {
  const a = await makeUser(options.a);
  const b = await makeUser(options.b);
  await authed(a.token).post('/interactions').send({ toUserId: b.id, type: 'LIKE' });
  const res = await authed(b.token).post('/interactions').send({ toUserId: a.id, type: 'LIKE' });
  return { a, b, connectionId: res.body.data.connection.id };
}

const send = (user, connectionId, body) =>
  authed(user.token).post(`/connections/${connectionId}/messages`).send(body);

const list = (user, connectionId, query = '') =>
  authed(user.token).get(`/connections/${connectionId}/messages${query}`);

describe('POST /connections/:id/messages', () => {
  it('stores and returns the message', async () => {
    const { a, connectionId } = await connectedPair();
    const res = await send(a, connectionId, { body: 'Namaste! Coffee this week?' });
    expect(res.status).toBe(201);
    expect(res.body.data).toEqual({
      id: expect.any(Number),
      connectionId,
      senderId: a.id,
      body: 'Namaste! Coffee this week?',
      clientId: null,
      createdAt: expect.any(String),
      readAt: null,
    });
  });

  it('cleans the text: control, bidi-override and zero-width characters removed', async () => {
    const { a, connectionId } = await connectedPair();
    const rlo = String.fromCharCode(0x202e); // right-to-left override
    const zwsp = String.fromCharCode(0x200b); // zero-width space
    const bell = String.fromCharCode(7);
    const res = await send(a, connectionId, {
      body: `  Hi${bell}${zwsp}\r\n\r\n\r\n${rlo}gpj.exe  `,
    });
    expect(res.status).toBe(201);
    expect(res.body.data.body).toBe('Hi\n\ngpj.exe');
  });

  it('stores SQL-looking text verbatim (parameterised queries)', async () => {
    const { a, connectionId } = await connectedPair();
    const text = "'); DROP TABLE messages; --";
    const res = await send(a, connectionId, { body: text });
    expect(res.body.data.body).toBe(text);
    const [rows] = await pool.query('SELECT COUNT(*) AS n FROM messages');
    expect(rows[0].n).toBe(1);
  });

  it('counts length in characters: 1000 emoji fit, 1001 characters do not', async () => {
    const { a, connectionId } = await connectedPair();
    const emoji = String.fromCodePoint(0x1f600);
    expect((await send(a, connectionId, { body: emoji.repeat(1000) })).status).toBe(201);
    const tooLong = await send(a, connectionId, { body: 'x'.repeat(1001) });
    expect(tooLong.status).toBe(422);
    expect(tooLong.body.error.details[0].path).toBe('body');
  });

  it.each([
    ['empty', { body: '' }],
    ['only whitespace and control characters', { body: ` \n\t${String.fromCharCode(0)} ` }],
    ['not text', { body: 42 }],
    ['missing', {}],
    ['bad clientId', { body: 'hi', clientId: 'has spaces!' }],
    ['unknown key', { body: 'hi', senderId: 1 }],
  ])('rejects %s (422)', async (_label, body) => {
    const { a, connectionId } = await connectedPair();
    const res = await send(a, connectionId, body);
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });

  it('stores a retried clientId once and returns the original (200)', async () => {
    const { a, connectionId } = await connectedPair();
    const first = await send(a, connectionId, { body: 'Hello', clientId: 'c-123' });
    const retry = await send(a, connectionId, { body: 'Hello', clientId: 'c-123' });
    expect(first.status).toBe(201);
    expect(retry.status).toBe(200);
    expect(retry.body.data.id).toBe(first.body.data.id);
    const [rows] = await pool.query('SELECT COUNT(*) AS n FROM messages WHERE client_id = ?', [
      'c-123',
    ]);
    expect(rows[0].n).toBe(1);
  });

  it('refuses a clientId that was already used in another chat (409)', async () => {
    const { a, b, connectionId } = await connectedPair();
    const c = await makeUser();
    await authed(a.token).post('/interactions').send({ toUserId: c.id, type: 'LIKE' });
    const other = await authed(c.token)
      .post('/interactions')
      .send({ toUserId: a.id, type: 'LIKE' });
    await send(a, connectionId, { body: 'to b', clientId: 'same-id' });
    const res = await send(a, other.body.data.connection.id, { body: 'to c', clientId: 'same-id' });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('CLIENT_ID_REUSED');
    expect(b.id).toBeDefined();
  });

  it('answers 404 for outsiders, ended connections, blocks and suspended partners', async () => {
    const pair = await connectedPair();
    const outsider = await makeUser();
    expect((await send(outsider, pair.connectionId, { body: 'hi' })).status).toBe(404);

    const unmatched = await connectedPair();
    await authed(unmatched.a.token).delete(`/connections/${unmatched.connectionId}`);
    expect((await send(unmatched.b, unmatched.connectionId, { body: 'hi' })).status).toBe(404);

    const blocked = await connectedPair();
    await block(blocked.b.id, blocked.a.id); // Phase 5 also flips the connection to BLOCKED
    expect((await send(blocked.a, blocked.connectionId, { body: 'hi' })).status).toBe(404);

    const suspended = await connectedPair();
    await pool.query("UPDATE users SET status = 'SUSPENDED' WHERE id = ?", [suspended.b.id]);
    const res = await send(suspended.a, suspended.connectionId, { body: 'hi' });
    expect(res.status).toBe(404);
    expect(res.body.error.code).toBe('CONNECTION_NOT_FOUND');

    const [rows] = await pool.query('SELECT COUNT(*) AS n FROM messages');
    expect(rows[0].n).toBe(0);
  });

  it('limits REST sends to 20 per 10 seconds per user', async () => {
    const { a, connectionId } = await connectedPair();
    const statuses = [];
    for (let i = 0; i < 21; i += 1)
      statuses.push((await send(a, connectionId, { body: `m${i}` })).status);
    expect(statuses.slice(0, 20).every((s) => s === 201)).toBe(true);
    expect(statuses[20]).toBe(429);
  });
});

describe('GET /connections/:id/messages', () => {
  it('pages from newest to oldest, each page in chronological order', async () => {
    const { a, b, connectionId } = await connectedPair();
    for (let i = 1; i <= 7; i += 1) await send(i % 2 ? a : b, connectionId, { body: `m${i}` });

    const first = await list(a, connectionId, '?limit=3');
    expect(first.status).toBe(200);
    expect(first.body.data.map((m) => m.body)).toEqual(['m5', 'm6', 'm7']);
    expect(first.body.meta.nextBefore).toBe(first.body.data[0].id);

    const second = await list(a, connectionId, `?limit=3&before=${first.body.meta.nextBefore}`);
    expect(second.body.data.map((m) => m.body)).toEqual(['m2', 'm3', 'm4']);

    const last = await list(a, connectionId, `?limit=3&before=${second.body.meta.nextBefore}`);
    expect(last.body.data.map((m) => m.body)).toEqual(['m1']);
    expect(last.body.meta.nextBefore).toBeNull();

    const both = await list(b, connectionId);
    expect(both.body.data).toHaveLength(7);
  });

  it('is empty for a new connection and 404 for outsiders', async () => {
    const { a, connectionId } = await connectedPair();
    const res = await list(a, connectionId);
    expect(res.body).toEqual({ data: [], meta: { nextBefore: null } });

    const outsider = await makeUser();
    const denied = await list(outsider, connectionId);
    expect(denied.status).toBe(404);
  });

  it.each(['?limit=0', '?limit=51', '?before=abc', '?before=-4'])('validates %s', async (query) => {
    const { a, connectionId } = await connectedPair();
    expect((await list(a, connectionId, query)).status).toBe(422);
  });
});

describe('POST /connections/:id/read (read receipts)', () => {
  it("marks only the other user's messages read and updates unread counts", async () => {
    const { a, b, connectionId } = await connectedPair();
    await send(a, connectionId, { body: 'one' });
    await send(a, connectionId, { body: 'two' });
    await send(b, connectionId, { body: 'mine' });

    const before = await authed(b.token).get('/connections');
    expect(before.body.data[0].unreadCount).toBe(2);

    const res = await authed(b.token).post(`/connections/${connectionId}/read`).send({});
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ connectionId, readerId: b.id, updated: 2 });
    expect(res.body.data.readAt).not.toBeNull();

    const after = await authed(b.token).get('/connections');
    expect(after.body.data[0].unreadCount).toBe(0);
    // b's own message is still unread for a
    expect((await authed(a.token).get('/connections')).body.data[0].unreadCount).toBe(1);

    const messages = await list(a, connectionId);
    const readAt = Object.fromEntries(messages.body.data.map((m) => [m.body, m.readAt]));
    expect(readAt.one).not.toBeNull();
    expect(readAt.two).not.toBeNull();
    expect(readAt.mine).toBeNull();

    const again = await authed(b.token).post(`/connections/${connectionId}/read`).send({});
    expect(again.body.data.updated).toBe(0);
  });

  it('can mark read up to a given message', async () => {
    const { a, b, connectionId } = await connectedPair();
    const first = await send(a, connectionId, { body: 'one' });
    await send(a, connectionId, { body: 'two' });
    const res = await authed(b.token)
      .post(`/connections/${connectionId}/read`)
      .send({ upToMessageId: first.body.data.id });
    expect(res.body.data).toMatchObject({ updated: 1, upToMessageId: first.body.data.id });
    expect((await authed(b.token).get('/connections')).body.data[0].unreadCount).toBe(1);
  });

  it('is 404 for outsiders', async () => {
    const { connectionId } = await connectedPair();
    const outsider = await makeUser();
    const res = await authed(outsider.token).post(`/connections/${connectionId}/read`).send({});
    expect(res.status).toBe(404);
  });
});
