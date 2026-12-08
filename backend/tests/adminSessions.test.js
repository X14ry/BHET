'use strict';

const { pool, closePool } = require('../src/config/db');
const payments = require('../src/modules/payments/service');
const devTools = require('../src/modules/admin/devTools');
const { nepalWeekday } = require('../src/utils/nepalTime');
const { authed } = require('./helpers/auth');
const { makeUser, makeAdmin, resetUsers, venueId } = require('./helpers/fixtures');
const { startRealtimeServer, nextEvent } = require('./helpers/socket');

const ALL_WEEK = [1, 2, 3, 4, 5, 6, 7].map((weekday) => ({ weekday, startTime: '10:00' }));

let rt;
beforeAll(async () => {
  rt = await startRealtimeServer();
});
async function cleanUp() {
  await resetUsers(); // cascades to bookings, payments and wallets
  await pool.query("DELETE FROM activities WHERE title LIKE 'Test %'");
}
beforeEach(cleanUp);
afterEach(() => {
  rt.disconnectAll();
  jest.restoreAllMocks();
});
afterAll(async () => {
  await cleanUp();
  await rt.close();
  await closePool();
});

async function makeActivity(admin, overrides = {}) {
  const res = await authed(admin.token)
    .post('/admin/activities')
    .send({
      title: 'Test cooking class',
      summary: 'Cook dal bhat together.',
      description: 'A small cooking class. Ingredients included.',
      category: 'FOOD',
      hostName: 'BHET Community',
      venueId: await venueId(),
      priceNpr: 300,
      capacity: 3,
      durationMinutes: 120,
      schedules: ALL_WEEK,
      ...overrides,
    });
  expect(res.status).toBe(201);
  return res.body.data;
}

async function firstSession(user, activityId) {
  const res = await authed(user.token).get(`/activities/${activityId}`);
  return res.body.data.sessions[0].startsAt;
}

/** Books `startsAt` for a new user: paid from the wallet, by eSewa (a hold), or free. */
async function book(activityId, startsAt, method) {
  const user = await makeUser();
  if (method === 'WALLET') await devTools.walletCredit({ userId: user.id, amountNpr: 300 });
  const res = await authed(user.token)
    .post(`/activities/${activityId}/bookings`)
    .send({ startsAt, attendeeName: 'Asha', consent: true, method });
  expect(res.status).toBe(201);
  return { user, booking: res.body.data.booking, checkout: res.body.data.checkout };
}

const balance = async (user) => (await authed(user.token).get('/me/wallet')).body.data.balanceNpr;

describe('access', () => {
  it('needs an admin role on every session and developer route', async () => {
    const user = await makeUser();
    const at = new Date(Date.now() + 86_400_000).toISOString();
    const calls = [
      (api) => api.get('/admin/activities/1/sessions'),
      (api) => api.get(`/admin/activities/1/bookings?startsAt=${encodeURIComponent(at)}`),
      (api) => api.post('/admin/activities/1/sessions/cancel').send({ startsAt: at }),
      (api) => api.post('/admin/activities/1/sessions/reopen').send({ startsAt: at }),
      (api) => api.post('/admin/bookings/1/cancel').send({}),
      (api) => api.get('/admin/dev/status'),
      (api) => api.post('/admin/dev/activities/1/demo-bookings').send({}),
      (api) => api.post('/admin/dev/wallet-credit').send({ userId: 1, amountNpr: 500 }),
      (api) => api.delete('/admin/dev/demo-attendees'),
    ];
    for (const call of calls) {
      const res = await call(authed(user.token));
      expect(res.status).toBe(403);
      expect((await call(authed('nope'))).status).toBe(401);
    }
  });
});

describe('sessions and attendees', () => {
  it('lists sessions with places taken, and who booked one', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin);
    const viewer = await makeUser();
    const startsAt = await firstSession(viewer, activity.id);
    const paid = await book(activity.id, startsAt, 'WALLET');
    await book(activity.id, startsAt, 'ESEWA');

    const res = await authed(admin.token).get(`/admin/activities/${activity.id}/sessions`);
    expect(res.status).toBe(200);
    expect(res.body.data.activity).toMatchObject({ id: activity.id, capacity: 3, priceNpr: 300 });
    const sessions = res.body.data.sessions;
    expect(sessions.length).toBeGreaterThanOrEqual(28);
    const booked = sessions.find((s) => s.startsAt === startsAt);
    expect(booked).toMatchObject({
      status: 'OPEN',
      onSchedule: true,
      placesTaken: 2,
      confirmed: 1,
      holding: 1,
      cancellation: null,
      canCancel: true,
      canReopen: false,
    });

    const list = await authed(admin.token).get(
      `/admin/activities/${activity.id}/bookings?startsAt=${encodeURIComponent(startsAt)}`,
    );
    expect(list.status).toBe(200);
    expect(list.body.data.map((b) => b.status)).toEqual(['CONFIRMED', 'PENDING_PAYMENT']);
    expect(list.body.data[0]).toMatchObject({
      attendeeName: 'Asha',
      amountNpr: 300,
      refundedNpr: 0,
      user: { userId: paid.user.id },
      payment: { method: 'WALLET', status: 'COMPLETE' },
      canCancel: true,
    });
  });

  it('marks a full session', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin, { priceNpr: 0, capacity: 1 });
    const startsAt = await firstSession(await makeUser(), activity.id);
    await book(activity.id, startsAt, 'FREE');
    const res = await authed(admin.token).get(`/admin/activities/${activity.id}/sessions`);
    expect(res.body.data.sessions.find((s) => s.startsAt === startsAt).status).toBe('FULL');
  });
});

describe('POST /admin/activities/:id/sessions/cancel', () => {
  it('cancels every place, refunds paid ones, notifies people and closes the session', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin);
    const startsAt = await firstSession(await makeUser(), activity.id);
    const paid = await book(activity.id, startsAt, 'WALLET');
    const holding = await book(activity.id, startsAt, 'ESEWA');
    expect(await balance(paid.user)).toBe(0);
    const socket = await rt.connect(paid.user.token);
    const live = nextEvent(socket, 'booking:cancelled');

    const res = await authed(admin.token)
      .post(`/admin/activities/${activity.id}/sessions/cancel`)
      .send({ startsAt, reason: 'The venue is closed for a festival' });
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({
      cancelledBookings: 2,
      notified: 2,
      refundedNpr: 300,
      reason: 'The venue is closed for a festival',
    });
    expect(await live).toEqual({ bookingId: paid.booking.id, refundedNpr: 300 });

    // The paid place is refunded to the wallet and says why.
    expect(await balance(paid.user)).toBe(300);
    const mine = await authed(paid.user.token).get(`/me/bookings/${paid.booking.id}`);
    expect(mine.body.data).toMatchObject({
      status: 'CANCELLED',
      cancelledByBhet: true,
      cancelReason: 'The venue is closed for a festival',
      canCancel: false,
    });
    const feed = await authed(paid.user.token).get('/me/notifications');
    expect(feed.body.data[0]).toMatchObject({
      type: 'BOOKING_CANCELLED',
      bookingId: paid.booking.id,
      title: 'Booking cancelled',
      body: 'BHET cancelled one of your bookings. Rs 300 is back in your wallet.',
    });
    const holdFeed = await authed(holding.user.token).get('/me/notifications');
    expect(holdFeed.body.data[0].body).toBe('BHET cancelled one of your bookings. Tap to see why.');

    // A late eSewa payment for the cancelled hold is refunded, not confirmed.
    await payments.finalize(holding.booking.payment.id, 'REF-LATE');
    expect(await balance(holding.user)).toBe(300);
    const held = await authed(holding.user.token).get(`/me/bookings/${holding.booking.id}`);
    expect(held.body.data.status).toBe('CANCELLED');

    // Nobody can see or book the session any more.
    const other = await makeUser();
    const detail = await authed(other.token).get(`/activities/${activity.id}`);
    expect(detail.body.data.sessions.map((s) => s.startsAt)).not.toContain(startsAt);
    await devTools.walletCredit({ userId: other.id, amountNpr: 300 });
    const late = await authed(other.token)
      .post(`/activities/${activity.id}/bookings`)
      .send({ startsAt, attendeeName: 'Late', consent: true, method: 'WALLET' });
    expect(late.status).toBe(409);
    expect(late.body.error.code).toBe('SESSION_CANCELLED');

    const sessions = await authed(admin.token).get(`/admin/activities/${activity.id}/sessions`);
    expect(sessions.body.data.sessions.find((s) => s.startsAt === startsAt)).toMatchObject({
      status: 'CANCELLED',
      placesTaken: 0,
      cancelledBookings: 2,
      cancellation: {
        reason: 'The venue is closed for a festival',
        cancelledBy: { userId: admin.id },
      },
      canCancel: false,
      canReopen: true,
    });

    const revenue = await authed(admin.token).get('/admin/revenue');
    expect(revenue.body.data.byActivity.find((a) => a.activityId === activity.id)).toMatchObject({
      grossNpr: 600,
      refundedNpr: 600,
      netNpr: 0,
    });
    const [audit] = await pool.query(
      "SELECT actor_id FROM audit_log WHERE action = 'SESSION_CANCEL' AND entity_id = ?",
      [activity.id],
    );
    expect(audit).toEqual([{ actor_id: admin.id }]);

    const again = await authed(admin.token)
      .post(`/admin/activities/${activity.id}/sessions/cancel`)
      .send({ startsAt });
    expect(again.status).toBe(409);
    expect(again.body.error.code).toBe('SESSION_ALREADY_CANCELLED');
  });

  it('lets a booked weekly time be removed once its session is cancelled', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin, { priceNpr: 0 });
    const startsAt = await firstSession(await makeUser(), activity.id);
    await book(activity.id, startsAt, 'FREE');
    const day = nepalWeekday(new Date(startsAt));
    const others = ALL_WEEK.filter((s) => s.weekday !== day);
    const patch = () =>
      authed(admin.token).patch(`/admin/activities/${activity.id}`).send({ schedules: others });

    expect((await patch()).body.error.code).toBe('SESSION_HAS_BOOKINGS');
    await authed(admin.token)
      .post(`/admin/activities/${activity.id}/sessions/cancel`)
      .send({ startsAt });
    expect((await patch()).status).toBe(200);
  });

  it('refuses a time that is not a session, or has started', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin);
    const cancel = (startsAt) =>
      authed(admin.token)
        .post(`/admin/activities/${activity.id}/sessions/cancel`)
        .send({ startsAt });
    const offSchedule = new Date(Date.now() + 2 * 86_400_000);
    offSchedule.setUTCMinutes(7, 0, 0);
    let res = await cancel(offSchedule.toISOString());
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('INVALID_SESSION');
    res = await cancel(new Date(Date.now() - 3_600_000).toISOString());
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('SESSION_ALREADY_STARTED');
    res = await authed(admin.token)
      .post('/admin/activities/999999/sessions/cancel')
      .send({ startsAt: offSchedule.toISOString() });
    expect(res.status).toBe(404);
    res = await authed(admin.token)
      .post(`/admin/activities/${activity.id}/sessions/cancel`)
      .send({ startsAt: 'tomorrow' });
    expect(res.status).toBe(422);
  });
});

describe('POST /admin/activities/:id/sessions/reopen', () => {
  it('makes a cancelled session bookable again; cancelled places stay cancelled', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin, { priceNpr: 0 });
    const startsAt = await firstSession(await makeUser(), activity.id);
    const first = await book(activity.id, startsAt, 'FREE');
    await authed(admin.token)
      .post(`/admin/activities/${activity.id}/sessions/cancel`)
      .send({ startsAt });

    const res = await authed(admin.token)
      .post(`/admin/activities/${activity.id}/sessions/reopen`)
      .send({ startsAt });
    expect(res.status).toBe(200);
    expect(res.body.data.reopened).toBe(true);
    await book(activity.id, startsAt, 'FREE');
    const mine = await authed(first.user.token).get(`/me/bookings/${first.booking.id}`);
    expect(mine.body.data.status).toBe('CANCELLED');

    const again = await authed(admin.token)
      .post(`/admin/activities/${activity.id}/sessions/reopen`)
      .send({ startsAt });
    expect(again.status).toBe(404);
    expect(again.body.error.code).toBe('SESSION_NOT_CANCELLED');
  });
});

describe('POST /admin/bookings/:id/cancel', () => {
  it('cancels one booking with a refund and a notification', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin);
    const startsAt = await firstSession(await makeUser(), activity.id);
    const { user, booking } = await book(activity.id, startsAt, 'WALLET');
    const other = await book(activity.id, startsAt, 'WALLET');

    const res = await authed(admin.token)
      .post(`/admin/bookings/${booking.id}/cancel`)
      .send({ reason: 'Asked us by phone' });
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({
      id: booking.id,
      status: 'CANCELLED',
      refundedNpr: 300,
      cancelledByBhet: true,
      cancelReason: 'Asked us by phone',
      canCancel: false,
    });
    expect(await balance(user)).toBe(300);
    expect(await balance(other.user)).toBe(0); // the rest of the session is untouched
    const feed = await authed(user.token).get('/me/notifications');
    expect(feed.body.data[0]).toMatchObject({ type: 'BOOKING_CANCELLED' });

    const again = await authed(admin.token).post(`/admin/bookings/${booking.id}/cancel`).send({});
    expect(again.status).toBe(409);
    expect(again.body.error.code).toBe('BOOKING_ALREADY_CANCELLED');
    expect(await balance(user)).toBe(300); // refunded once
    expect((await authed(admin.token).post('/admin/bookings/999999/cancel').send({})).status).toBe(
      404,
    );
  });
});

describe('developer tools', () => {
  it('reports the environment', async () => {
    const admin = await makeAdmin();
    const res = await authed(admin.token).get('/admin/dev/status');
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({
      environment: 'test',
      esewaMode: 'TEST',
      devOtpInResponses: false,
      demoAttendees: 0,
    });
  });

  it('fills a session with demo attendees through the real booking flow, then removes them', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin, { capacity: 4 });
    const res = await authed(admin.token)
      .post(`/admin/dev/activities/${activity.id}/demo-bookings`)
      .send({ count: 2, holds: 1 });
    expect(res.status).toBe(201);
    expect(res.body.data).toMatchObject({ confirmed: 2, holding: 1, stoppedBecause: null });
    const { startsAt } = res.body.data;

    const sessions = await authed(admin.token).get(`/admin/activities/${activity.id}/sessions`);
    expect(sessions.body.data.sessions.find((s) => s.startsAt === startsAt)).toMatchObject({
      confirmed: 2,
      holding: 1,
    });
    const people = await authed(admin.token).get(
      `/admin/activities/${activity.id}/bookings?startsAt=${encodeURIComponent(startsAt)}`,
    );
    expect(people.body.data[0]).toMatchObject({
      attendeeName: 'Test attendee 1',
      payment: { method: 'WALLET', status: 'COMPLETE' },
    });

    // The session has one place left: asking for three more stops when it is full.
    const more = await authed(admin.token)
      .post(`/admin/dev/activities/${activity.id}/demo-bookings`)
      .send({ startsAt, count: 3 });
    expect(more.body.data).toMatchObject({ confirmed: 1, stoppedBecause: 'SESSION_FULL' });
    expect((await authed(admin.token).get('/admin/dev/status')).body.data.demoAttendees).toBe(4);

    const removed = await authed(admin.token).delete('/admin/dev/demo-attendees');
    expect(removed.body.data).toEqual({ deleted: 4 });
    const empty = await authed(admin.token).get(
      `/admin/activities/${activity.id}/bookings?startsAt=${encodeURIComponent(startsAt)}`,
    );
    expect(empty.body.data).toEqual([]);
  });

  it('skips a cancelled session when no session is given', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin, { priceNpr: 0 });
    const first = await firstSession(await makeUser(), activity.id);
    await authed(admin.token)
      .post(`/admin/activities/${activity.id}/sessions/cancel`)
      .send({ startsAt: first });
    const res = await authed(admin.token)
      .post(`/admin/dev/activities/${activity.id}/demo-bookings`)
      .send({ count: 1 });
    expect(res.status).toBe(201);
    expect(res.body.data.confirmed).toBe(1);
    expect(new Date(res.body.data.startsAt).getTime()).toBeGreaterThan(new Date(first).getTime());
  });

  it('refuses holds for a free activity', async () => {
    const admin = await makeAdmin();
    const activity = await makeActivity(admin, { priceNpr: 0 });
    const res = await authed(admin.token)
      .post(`/admin/dev/activities/${activity.id}/demo-bookings`)
      .send({ count: 1, holds: 1 });
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('NO_HOLDS_WHEN_FREE');
  });

  it('credits a wallet with simulated money', async () => {
    const admin = await makeAdmin();
    const user = await makeUser();
    const res = await authed(admin.token)
      .post('/admin/dev/wallet-credit')
      .send({ userId: user.id, amountNpr: 1500 });
    expect(res.status).toBe(200);
    expect(res.body.data).toEqual({ userId: user.id, creditedNpr: 1500, balanceNpr: 1500 });
    const wallet = await authed(user.token).get('/me/wallet');
    expect(wallet.body.data.transactions[0]).toMatchObject({ type: 'TOP_UP', amountNpr: 1500 });
    const [[payment]] = await pool.query('SELECT provider_ref FROM payments WHERE user_id = ?', [
      user.id,
    ]);
    expect(payment.provider_ref).toBe('SIMULATED');
    const bad = await authed(admin.token)
      .post('/admin/dev/wallet-credit')
      .send({ userId: 999999, amountNpr: 500 });
    expect(bad.status).toBe(404);
  });

  it('does not exist in production', async () => {
    const admin = await makeAdmin();
    jest.spyOn(devTools, 'enabled').mockReturnValue(false);
    for (const res of [
      await authed(admin.token).get('/admin/dev/status'),
      await authed(admin.token).delete('/admin/dev/demo-attendees'),
    ]) {
      expect(res.status).toBe(404);
      expect(res.body.error.code).toBe('NOT_FOUND');
    }
  });
});
