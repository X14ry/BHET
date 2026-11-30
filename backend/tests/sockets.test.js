'use strict';

const jwt = require('jsonwebtoken');
const { env } = require('../src/config/env');
const { pool, closePool } = require('../src/config/db');
const tokens = require('../src/utils/tokens');
const { authed } = require('./helpers/auth');
const { makeUser, resetUsers } = require('./helpers/fixtures');
const { startRealtimeServer, ack, nextEvent, collect } = require('./helpers/socket');

let rt;

beforeAll(async () => {
  rt = await startRealtimeServer();
});

beforeEach(async () => {
  await resetUsers();
});

afterEach(() => {
  rt.disconnectAll();
});

afterAll(async () => {
  await rt.close();
  await closePool();
});

async function connectedPair() {
  const a = await makeUser({ displayName: 'Asha' });
  const b = await makeUser({ displayName: 'Bibek' });
  await authed(a.token).post('/interactions').send({ toUserId: b.id, type: 'LIKE' });
  const res = await authed(b.token).post('/interactions').send({ toUserId: a.id, type: 'LIKE' });
  return { a, b, connectionId: res.body.data.connection.id };
}

describe('handshake authentication', () => {
  it('rejects a missing, malformed, expired or forged token, and suspended accounts', async () => {
    expect((await rt.connectError()).data).toEqual({ code: 'UNAUTHORIZED' });
    expect((await rt.connectError('not-a-jwt')).data).toEqual({ code: 'INVALID_TOKEN' });

    const user = await makeUser();
    const past = Math.floor(Date.now() / 1000) - 3600;
    const expired = jwt.sign(
      { sub: String(user.id), iat: past, exp: past + 900 },
      env.JWT_ACCESS_SECRET,
      {
        issuer: tokens.ISSUER,
        audience: tokens.AUDIENCE,
      },
    );
    expect((await rt.connectError(expired)).data).toEqual({ code: 'TOKEN_EXPIRED' });

    const forged = jwt.sign({ sub: String(user.id) }, 'x'.repeat(48), {
      issuer: tokens.ISSUER,
      audience: tokens.AUDIENCE,
    });
    expect((await rt.connectError(forged)).data).toEqual({ code: 'INVALID_TOKEN' });

    const suspended = await makeUser({ status: 'SUSPENDED' });
    expect((await rt.connectError(suspended.token)).data).toEqual({ code: 'ACCOUNT_SUSPENDED' });
  });

  it('accepts a valid access token', async () => {
    const user = await makeUser();
    const socket = await rt.connect(user.token);
    expect(socket.connected).toBe(true);
  });
});

describe('chat:join (room authorisation)', () => {
  it("joins one's own connection and refuses anyone else's", async () => {
    const { a, connectionId } = await connectedPair();
    const outsider = await makeUser();
    const mine = await rt.connect(a.token);
    expect(await ack(mine, 'chat:join', { connectionId })).toEqual({ ok: true, connectionId });

    const theirs = await rt.connect(outsider.token);
    const denied = await ack(theirs, 'chat:join', { connectionId });
    expect(denied).toEqual({
      ok: false,
      error: { code: 'CONNECTION_NOT_FOUND', message: 'Connection not found' },
    });
    // Not in the room, so typing is refused
    const typing = await ack(theirs, 'chat:typing', { connectionId, isTyping: true });
    expect(typing.error.code).toBe('NOT_JOINED');
  });

  it('validates payloads, including a missing one', async () => {
    const user = await makeUser();
    const socket = await rt.connect(user.token);
    expect((await ack(socket, 'chat:join')).error.code).toBe('VALIDATION_ERROR');
    expect((await ack(socket, 'chat:join', { connectionId: 'abc' })).error.code).toBe(
      'VALIDATION_ERROR',
    );
  });
});

describe('chat:send', () => {
  it('stores the message and delivers it to every device of both users, and nobody else', async () => {
    const { a, b, connectionId } = await connectedPair();
    const outsider = await makeUser();
    const aPhone = await rt.connect(a.token);
    const aTablet = await rt.connect(a.token);
    const bPhone = await rt.connect(b.token); // has not joined the room: still gets it via user room
    const spy = await rt.connect(outsider.token);
    const spyInbox = collect(spy, 'chat:message', 500);

    const atB = nextEvent(bPhone, 'chat:message');
    const atTablet = nextEvent(aTablet, 'chat:message');
    const reply = await ack(aPhone, 'chat:send', {
      connectionId,
      body: 'Hi Bibek!',
      clientId: 'local-1',
    });

    expect(reply).toEqual({
      ok: true,
      created: true,
      message: expect.objectContaining({
        connectionId,
        senderId: a.id,
        body: 'Hi Bibek!',
        clientId: 'local-1',
      }),
    });
    expect(await atB).toEqual(reply.message);
    expect(await atTablet).toEqual(reply.message);
    expect(await spyInbox).toEqual([]);

    const [rows] = await pool.query('SELECT body FROM messages WHERE connection_id = ?', [
      connectionId,
    ]);
    expect(rows).toEqual([{ body: 'Hi Bibek!' }]);
  });

  it('applies the same cleaning and validation as REST', async () => {
    const { a, connectionId } = await connectedPair();
    const socket = await rt.connect(a.token);
    const rlo = String.fromCharCode(0x202e);
    const cleaned = await ack(socket, 'chat:send', { connectionId, body: ` ${rlo}hello\r\n ` });
    expect(cleaned.message.body).toBe('hello');

    const empty = await ack(socket, 'chat:send', { connectionId, body: '   ' });
    expect(empty).toMatchObject({ ok: false, error: { code: 'VALIDATION_ERROR' } });
    const long = await ack(socket, 'chat:send', { connectionId, body: 'x'.repeat(1001) });
    expect(long.error.code).toBe('VALIDATION_ERROR');
  });

  it('is idempotent per clientId: one row, one broadcast', async () => {
    const { a, b, connectionId } = await connectedPair();
    const sender = await rt.connect(a.token);
    const receiver = await rt.connect(b.token);
    const inbox = collect(receiver, 'chat:message', 600);
    const first = await ack(sender, 'chat:send', {
      connectionId,
      body: 'once',
      clientId: 'retry-me',
    });
    const retry = await ack(sender, 'chat:send', {
      connectionId,
      body: 'once',
      clientId: 'retry-me',
    });
    expect(retry).toEqual({ ok: true, created: false, message: first.message });
    expect(await inbox).toHaveLength(1);
  });

  it('refuses sends to an ended connection', async () => {
    const { a, b, connectionId } = await connectedPair();
    await authed(b.token).delete(`/connections/${connectionId}`);
    const socket = await rt.connect(a.token);
    const reply = await ack(socket, 'chat:send', { connectionId, body: 'still there?' });
    expect(reply.error.code).toBe('CONNECTION_NOT_FOUND');
    const [rows] = await pool.query('SELECT COUNT(*) AS n FROM messages');
    expect(rows[0].n).toBe(0);
  });

  it('limits each socket to 20 messages per 10 seconds', async () => {
    const { a, connectionId } = await connectedPair();
    const socket = await rt.connect(a.token);
    const replies = [];
    for (let i = 0; i < 21; i += 1)
      replies.push(await ack(socket, 'chat:send', { connectionId, body: `m${i}` }));
    expect(replies.slice(0, 20).every((r) => r.ok)).toBe(true);
    expect(replies[20]).toEqual({
      ok: false,
      error: {
        code: 'RATE_LIMITED',
        message: 'You are sending messages too fast. Please slow down.',
      },
    });
  });

  it('drops a connection that sends an oversized payload', async () => {
    const { a, connectionId } = await connectedPair();
    const socket = await rt.connect(a.token);
    const closed = nextEvent(socket, 'disconnect', { timeout: 3000 });
    socket.emit('chat:send', { connectionId, body: 'x'.repeat(20 * 1024) });
    await expect(closed).resolves.toBeDefined();
  });

  it('pushes REST-sent messages to sockets too', async () => {
    const { a, b, connectionId } = await connectedPair();
    const receiver = await rt.connect(b.token);
    const received = nextEvent(receiver, 'chat:message');
    await authed(a.token).post(`/connections/${connectionId}/messages`).send({ body: 'via REST' });
    expect((await received).body).toBe('via REST');
  });
});

describe('chat:typing and chat:read', () => {
  it('relays typing only to the other user in the open chat', async () => {
    const { a, b, connectionId } = await connectedPair();
    const aSocket = await rt.connect(a.token);
    const bSocket = await rt.connect(b.token);
    await ack(aSocket, 'chat:join', { connectionId });
    await ack(bSocket, 'chat:join', { connectionId });

    const ownEcho = collect(aSocket, 'chat:typing', 400);
    const atB = nextEvent(bSocket, 'chat:typing');
    expect(await ack(aSocket, 'chat:typing', { connectionId, isTyping: true })).toEqual({
      ok: true,
    });
    expect(await atB).toEqual({ connectionId, userId: a.id, isTyping: true });
    expect(await ownEcho).toEqual([]);
  });

  it('sends read receipts to the sender', async () => {
    const { a, b, connectionId } = await connectedPair();
    const aSocket = await rt.connect(a.token);
    const bSocket = await rt.connect(b.token);
    const sent = await ack(aSocket, 'chat:send', { connectionId, body: 'did you see this?' });

    const receiptAtA = nextEvent(aSocket, 'chat:read');
    const reply = await ack(bSocket, 'chat:read', { connectionId });
    expect(reply.ok).toBe(true);
    expect(await receiptAtA).toMatchObject({
      connectionId,
      readerId: b.id,
      upToMessageId: sent.message.id,
      updated: 1,
    });
    const [rows] = await pool.query('SELECT read_at FROM messages WHERE id = ?', [sent.message.id]);
    expect(rows[0].read_at).not.toBeNull();
  });
});

describe('connection:new and connection:removed', () => {
  it('tells both users about a new match, each from their own side', async () => {
    const a = await makeUser({ displayName: 'Asha' });
    const b = await makeUser({ displayName: 'Bibek' });
    const aSocket = await rt.connect(a.token);
    const bSocket = await rt.connect(b.token);
    const atA = nextEvent(aSocket, 'connection:new');
    const atB = nextEvent(bSocket, 'connection:new');

    await authed(a.token).post('/interactions').send({ toUserId: b.id, type: 'LIKE' });
    await authed(b.token).post('/interactions').send({ toUserId: a.id, type: 'LIKE' });

    expect((await atA).otherUser.displayName).toBe('Bibek');
    expect((await atB).otherUser.displayName).toBe('Asha');
    expect((await atA).icebreakers).toHaveLength(3);
  });

  it('announces an unmatch to both users and closes the chat room', async () => {
    const { a, b, connectionId } = await connectedPair();
    const aSocket = await rt.connect(a.token);
    const bSocket = await rt.connect(b.token);
    await ack(aSocket, 'chat:join', { connectionId });

    const atA = nextEvent(aSocket, 'connection:removed');
    const atB = nextEvent(bSocket, 'connection:removed');
    await authed(b.token).delete(`/connections/${connectionId}`);
    expect(await atA).toEqual({ connectionId, reason: 'UNMATCHED' });
    expect(await atB).toEqual({ connectionId, reason: 'UNMATCHED' });

    const typing = await ack(aSocket, 'chat:typing', { connectionId, isTyping: true });
    expect(typing.error.code).toBe('NOT_JOINED');
  });

  it('announces removal when a connected user is hidden', async () => {
    const { a, b, connectionId } = await connectedPair();
    const bSocket = await rt.connect(b.token);
    const removed = nextEvent(bSocket, 'connection:removed');
    await authed(a.token).post('/interactions').send({ toUserId: b.id, type: 'HIDE' });
    expect(await removed).toEqual({ connectionId, reason: 'UNMATCHED' });
  });
});
