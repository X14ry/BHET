'use strict';

/**
 * Push notifications with a fake FCM transport (real FCM needs a Firebase
 * project). FCM_ENABLED is false in tests, so nothing reaches Firebase.
 */
const { pool, closePool } = require('../src/config/db');
const push = require('../src/services/push');
const { authed } = require('./helpers/auth');
const {
  makeUser,
  resetUsers,
  connectedPair,
  venueId,
  hoursFromNow,
} = require('./helpers/fixtures');
const { runCheckinSweep } = require('../src/modules/meetups/checkin');

function fakeTransport({ fail = new Set(), throws = false } = {}) {
  const calls = [];
  return {
    calls,
    async send(message) {
      calls.push(message);
      if (throws) throw new Error('FCM is down');
      return {
        responses: message.tokens.map((token) =>
          fail.has(token)
            ? { success: false, error: { code: 'messaging/registration-token-not-registered' } }
            : { success: true },
        ),
      };
    },
  };
}

/** Waits until `predicate()` is true (pushes run in the background after the response). */
async function eventually(predicate, timeoutMs = 2000) {
  const start = Date.now();
  while (!predicate()) {
    if (Date.now() - start > timeoutMs) throw new Error('timed out waiting for a push');
    await new Promise((resolve) => setTimeout(resolve, 20));
  }
}

const registerDevice = (user, fcmToken) =>
  authed(user.token).post('/me/device-token').send({ fcmToken, platform: 'ANDROID' });

beforeEach(async () => {
  await resetUsers();
});
afterEach(() => push.setTransport(null));
afterAll(async () => {
  await closePool();
});

describe('services/push', () => {
  it('is off by default (FCM_ENABLED=false)', () => {
    expect(push.isEnabled()).toBe(false);
  });

  it('sends to every device of the users and deletes tokens FCM rejects', async () => {
    const user = await makeUser();
    await registerDevice(user, 'good-token');
    await registerDevice(user, 'dead-token');
    const transport = fakeTransport({ fail: new Set(['dead-token']) });
    push.setTransport(transport);

    const result = await push.sendToUsers([user.id], {
      title: 'T',
      body: 'B',
      data: { connectionId: 5 },
    });
    expect(result).toEqual({ sent: 1, failed: 1, removed: 1 });
    expect(transport.calls[0]).toMatchObject({
      tokens: expect.arrayContaining(['good-token', 'dead-token']),
      notification: { title: 'T', body: 'B' },
      data: { connectionId: '5' }, // FCM data values are strings
    });
    const [rows] = await pool.query('SELECT fcm_token FROM device_tokens WHERE user_id = ?', [
      user.id,
    ]);
    expect(rows).toEqual([{ fcm_token: 'good-token' }]);
  });

  it('does nothing without devices, and never throws when FCM fails', async () => {
    const user = await makeUser();
    const transport = fakeTransport({ throws: true });
    push.setTransport(transport);
    expect(await push.sendToUsers([user.id], { title: 'T', body: 'B' })).toEqual({
      sent: 0,
      failed: 0,
      removed: 0,
    });
    expect(transport.calls).toHaveLength(0);

    await registerDevice(user, 'token-1');
    await expect(push.sendToUsers([user.id], { title: 'T', body: 'B' })).resolves.toEqual({
      sent: 0,
      failed: 0,
      removed: 0,
    });
  });
});

describe('what triggers a push', () => {
  it('a new message: to the recipient, without the message text', async () => {
    const { a, b, connectionId } = await connectedPair();
    await registerDevice(b, 'bibek-phone');
    await registerDevice(a, 'asha-phone');
    const transport = fakeTransport();
    push.setTransport(transport);

    await authed(a.token)
      .post(`/connections/${connectionId}/messages`)
      .send({ body: 'My secret plan' });
    await eventually(() => transport.calls.length === 1);
    expect(transport.calls[0]).toMatchObject({
      tokens: ['bibek-phone'],
      notification: { title: 'New message', body: 'Asha sent you a message' },
      data: { type: 'CHAT_MESSAGE', connectionId: String(connectionId) },
    });
    expect(JSON.stringify(transport.calls)).not.toContain('secret');
  });

  it('a new match: to both people', async () => {
    const a = await makeUser({ displayName: 'Asha' });
    const b = await makeUser({ displayName: 'Bibek' });
    await registerDevice(a, 'asha-phone');
    await registerDevice(b, 'bibek-phone');
    const transport = fakeTransport();
    push.setTransport(transport);

    await authed(a.token).post('/interactions').send({ toUserId: b.id, type: 'LIKE' });
    expect(transport.calls).toHaveLength(0); // no match yet
    await authed(b.token).post('/interactions').send({ toUserId: a.id, type: 'LIKE' });
    await eventually(() => transport.calls.length === 2);
    const bodies = Object.fromEntries(
      transport.calls.map((c) => [c.tokens[0], c.notification.body]),
    );
    expect(bodies).toEqual({
      'asha-phone': 'You and Bibek are now connected',
      'bibek-phone': 'You and Asha are now connected',
    });
  });

  it('meetup updates: to the other person; check-in: to both', async () => {
    const { a, b, connectionId } = await connectedPair();
    await registerDevice(a, 'asha-phone');
    await registerDevice(b, 'bibek-phone');
    const transport = fakeTransport();
    push.setTransport(transport);

    const plan = await authed(a.token)
      .post(`/connections/${connectionId}/meetups`)
      .send({ venueId: await venueId(), scheduledAt: hoursFromNow(24) });
    await eventually(() => transport.calls.length === 1);
    expect(transport.calls[0]).toMatchObject({
      tokens: ['bibek-phone'],
      notification: { body: 'Asha proposed a meetup' },
      data: { type: 'MEETUP', status: 'PROPOSED' },
    });

    await authed(b.token).patch(`/meetups/${plan.body.data.id}`).send({ action: 'ACCEPT' });
    await eventually(() => transport.calls.length === 2);
    expect(transport.calls[1]).toMatchObject({
      tokens: ['asha-phone'],
      notification: { body: 'Bibek accepted your meetup plan' },
    });

    await pool.query(
      'UPDATE meetup_plans SET scheduled_at = CURRENT_TIMESTAMP(3) - INTERVAL 61 MINUTE WHERE id = ?',
      [plan.body.data.id],
    );
    await runCheckinSweep();
    await eventually(() => transport.calls.length === 3);
    expect(transport.calls[2]).toMatchObject({
      tokens: expect.arrayContaining(['asha-phone', 'bibek-phone']),
      notification: { title: 'Are you safe?' },
      data: { type: 'SAFETY_CHECKIN', meetupId: String(plan.body.data.id) },
    });
  });

  it('a failing push never fails the request', async () => {
    const { a, b, connectionId } = await connectedPair();
    await registerDevice(b, 'bibek-phone');
    push.setTransport(fakeTransport({ throws: true }));
    const res = await authed(a.token)
      .post(`/connections/${connectionId}/messages`)
      .send({ body: 'hi' });
    expect(res.status).toBe(201);
  });
});
