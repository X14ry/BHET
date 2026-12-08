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
const { runCheckinSweep } = require('../src/modules/meetups/checkin');

beforeEach(async () => {
  await resetUsers();
});
afterAll(async () => {
  await closePool();
});

const list = (user) => authed(user.token).get('/me/notifications');
const send = (user, connectionId, body) =>
  authed(user.token).post(`/connections/${connectionId}/messages`).send({ body });

describe('/me/notifications', () => {
  it('lists a new connection for both people, newest first, with the unread count', async () => {
    const { a, b, connectionId } = await connectedPair();
    for (const [me, other] of [
      [a, 'Bibek'],
      [b, 'Asha'],
    ]) {
      const res = await list(me);
      expect(res.status).toBe(200);
      expect(res.headers['cache-control']).toBe('no-store');
      expect(res.body.meta).toEqual({ unreadCount: 1 });
      expect(res.body.data).toEqual([
        {
          id: expect.any(Number),
          type: 'NEW_CONNECTION',
          title: "It's mutual!",
          body: `You and ${other} are now connected`,
          count: 1,
          connectionId,
          meetupId: null,
          bookingId: null,
          meetupStatus: null,
          actor: { userId: expect.any(Number), displayName: other },
          read: false,
          readAt: null,
          createdAt: expect.any(String),
        },
      ]);
    }
    expect((await authed('nope').get('/me/notifications')).status).toBe(401);
  });

  it('groups unread messages of one chat; reading the chat reads them', async () => {
    const { a, b, connectionId } = await connectedPair();
    await authed(b.token).post('/me/notifications/read-all');
    await send(a, connectionId, 'Hi');
    await send(a, connectionId, 'Free on Saturday?');

    let res = await list(b);
    const chat = res.body.data.filter((n) => n.type === 'CHAT_MESSAGE');
    expect(chat).toHaveLength(1);
    expect(chat[0]).toMatchObject({ count: 2, body: 'Asha sent you 2 messages', read: false });
    // Never the message text (lock screens).
    expect(JSON.stringify(res.body)).not.toContain('Saturday');
    expect(res.body.meta.unreadCount).toBe(1);
    expect((await list(a)).body.data.some((n) => n.type === 'CHAT_MESSAGE')).toBe(false);

    await authed(b.token).post(`/connections/${connectionId}/read`).send({});
    res = await list(b);
    expect(res.body.meta.unreadCount).toBe(0);

    // The next message starts a new row.
    await send(a, connectionId, 'Hello again');
    res = await list(b);
    expect(res.body.data.filter((n) => n.type === 'CHAT_MESSAGE')).toHaveLength(2);
    expect(res.body.data[0]).toMatchObject({ body: 'Asha sent you a message', read: false });
  });

  it('records meetup updates for the other person', async () => {
    const { a, b, connectionId } = await connectedPair();
    const plan = await authed(a.token)
      .post(`/connections/${connectionId}/meetups`)
      .send({ venueId: await venueId('Garden of Dreams'), scheduledAt: hoursFromNow(48) });
    const meetupId = plan.body.data.id;
    await authed(b.token).patch(`/meetups/${meetupId}`).send({ action: 'ACCEPT' });

    expect((await list(b)).body.data[0]).toMatchObject({
      type: 'MEETUP',
      body: 'Asha proposed a meetup',
      meetupId,
      meetupStatus: 'PROPOSED',
    });
    expect((await list(a)).body.data[0]).toMatchObject({
      type: 'MEETUP',
      body: 'Bibek accepted your meetup plan',
      meetupStatus: 'ACCEPTED',
    });

    await pool.query(
      'UPDATE meetup_plans SET scheduled_at = CURRENT_TIMESTAMP(3) - INTERVAL 90 MINUTE WHERE id = ?',
      [meetupId],
    );
    expect(await runCheckinSweep()).toBe(1);
    expect((await list(a)).body.data[0]).toMatchObject({
      type: 'SAFETY_CHECKIN',
      title: 'Are you safe?',
      meetupId,
    });
  });

  it('marks one or all as read; only your own', async () => {
    const { a, b } = await connectedPair();
    const [mine] = (await list(a)).body.data;
    const [theirs] = (await list(b)).body.data;

    const res = await authed(a.token).patch(`/me/notifications/${mine.id}/read`);
    expect(res.status).toBe(200);
    expect(res.body.data).toEqual({ id: mine.id, read: true, unreadCount: 0 });
    expect((await list(a)).body.data[0]).toMatchObject({ read: true, readAt: expect.any(String) });

    const other = await authed(a.token).patch(`/me/notifications/${theirs.id}/read`);
    expect(other.status).toBe(404);
    expect(other.body.error.code).toBe('NOTIFICATION_NOT_FOUND');
    expect((await authed(a.token).patch('/me/notifications/abc/read')).status).toBe(422);

    const all = await authed(b.token).post('/me/notifications/read-all');
    expect(all.body.data).toEqual({ updated: 1, unreadCount: 0 });
  });

  it('hides notifications about an ended connection', async () => {
    const { a, b, connectionId } = await connectedPair();
    await send(a, connectionId, 'Hi');
    expect((await list(b)).body.data).toHaveLength(2);
    await authed(b.token).post('/safety/block').send({ userId: a.id });
    const res = await list(b);
    expect(res.body.data).toEqual([]);
    expect(res.body.meta.unreadCount).toBe(0);
  });

  it('is in the data export and goes with the account', async () => {
    const { a, b } = await connectedPair();
    const exported = await authed(a.token).get('/me/export');
    expect(exported.body.data.notifications).toEqual([
      expect.objectContaining({ type: 'NEW_CONNECTION', readAt: null }),
    ]);
    await pool.query('DELETE FROM users WHERE id = ?', [a.id]);
    const [rows] = await pool.query('SELECT * FROM notifications');
    expect(rows).toEqual([]); // b's row was about a, so it went too
    expect(b.id).toEqual(expect.any(Number));
  });

  it('a user with no events has an empty list', async () => {
    const user = await makeUser();
    const res = await list(user);
    expect(res.body).toEqual({ data: [], meta: { unreadCount: 0 } });
  });
});
