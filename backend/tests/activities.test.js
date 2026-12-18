'use strict';

const request = require('supertest');
const app = require('../src/app');
const { pool, closePool } = require('../src/config/db');
const esewa = require('../src/modules/payments/esewa');
const { nepalDate, partOfDay } = require('../src/utils/nepalTime');
const { authed } = require('./helpers/auth');
const { makeUser, resetUsers, connectedPair } = require('./helpers/fixtures');

/** eSewa's status API, faked: uuid -> { status, total_amount, ref_id }. */
const esewaStatus = new Map();
beforeAll(() => {
  esewa.setStatusFetcher(async (url) => {
    const uuid = new URL(url).searchParams.get('transaction_uuid');
    return (
      esewaStatus.get(uuid) ?? { status: 'NOT_FOUND', total_amount: 0, transaction_uuid: uuid }
    );
  });
});
beforeEach(async () => {
  esewaStatus.clear();
  await resetUsers();
  await pool.query('UPDATE activities SET capacity = 12 WHERE title = ?', ['Sunset trails']);
});
afterAll(async () => {
  esewa.setStatusFetcher(null);
  await closePool();
});

async function activityId(title) {
  const [rows] = await pool.query('SELECT id FROM activities WHERE title = ?', [title]);
  return rows[0].id;
}

async function detail(user, title) {
  const res = await authed(user.token).get(`/activities/${await activityId(title)}`);
  expect(res.status).toBe(200);
  return res.body.data;
}

async function book(user, title, overrides = {}) {
  const activity = await detail(user, title);
  return authed(user.token)
    .post(`/activities/${activity.id}/bookings`)
    .send({
      startsAt: activity.sessions[0].startsAt,
      attendeeName: 'Asha',
      consent: true,
      method: activity.priceNpr === 0 ? 'FREE' : 'ESEWA',
      ...overrides,
    });
}

/** The first session that starts more than 25 hours from now (still cancellable). */
async function sessionMoreThanADayAway(user, title) {
  const session = (await detail(user, title)).sessions.find(
    (s) => Date.parse(s.startsAt) - Date.now() > 25 * 3_600_000,
  );
  expect(session).toBeDefined();
  return session;
}

/** What eSewa appends to the success URL for a completed payment. */
function successData(uuid, total, { secret } = {}) {
  const fields = {
    transaction_code: '000AWEO',
    status: 'COMPLETE',
    total_amount: `${total}.0`,
    transaction_uuid: uuid,
    product_code: 'EPAYTEST',
    signed_field_names:
      'transaction_code,status,total_amount,transaction_uuid,product_code,signed_field_names',
  };
  const message = fields.signed_field_names
    .split(',')
    .map((name) => `${name}=${fields[name]}`)
    .join(',');
  const signature = secret
    ? require('crypto').createHmac('sha256', secret).update(message).digest('base64')
    : esewa.sign(message);
  return Buffer.from(JSON.stringify({ ...fields, signature })).toString('base64');
}

const paidByEsewa = (uuid, total) =>
  esewaStatus.set(uuid, {
    product_code: 'EPAYTEST',
    transaction_uuid: uuid,
    total_amount: Number(`${total}.0`),
    status: 'COMPLETE',
    ref_id: '0007G36',
  });

const balance = async (user) => (await authed(user.token).get('/me/wallet')).body.data.balanceNpr;

describe('GET /activities', () => {
  it('lists the demo activities with their next session and venue', async () => {
    const user = await makeUser();
    const res = await authed(user.token).get('/activities');
    expect(res.status).toBe(200);
    expect(res.body.data).toHaveLength(7);
    const sunset = res.body.data.find((a) => a.title === 'Sunset trails');
    expect(sunset).toMatchObject({
      category: 'OUTDOORS',
      priceNpr: 300,
      capacity: 12,
      venue: { name: 'Garden of Dreams', city: 'Kathmandu' },
      nextSession: { startsAt: expect.any(String), spotsLeft: 12 },
      goingCount: 0,
      fitsMyTime: false,
    });
    expect(new Date(sunset.nextSession.startsAt) - Date.now()).toBeGreaterThan(3_599_000);
    expect((await authed('nope').get('/activities')).status).toBe(401);
  });

  it('filters by category and by "fits my time"', async () => {
    const user = await makeUser();
    const games = await authed(user.token).get('/activities?category=GAMES');
    expect(games.body.data.map((a) => a.title)).toEqual(['Board games and momo']);
    expect((await authed(user.token).get('/activities?category=NOPE')).status).toBe(422);

    const lake = await detail(user, 'Lakeside stroll');
    const start = new Date(lake.sessions[0].startsAt);
    await authed(user.token)
      .put('/me/availability')
      .send({ slots: [{ date: nepalDate(start), part: partOfDay(start) }] });
    const fits = await authed(user.token).get('/activities?fitsMyTime=true');
    expect(fits.body.data.map((a) => a.title)).toContain('Lakeside stroll');
    expect(fits.body.data.every((a) => a.fitsMyTime)).toBe(true);
  });
});

describe('GET /activities/:id', () => {
  it('has the sessions of the next 4 weeks, the venue pin and who you know going', async () => {
    const { a, b } = await connectedPair();
    const d = await detail(a, 'Sunset trails');
    expect(d.sessions.length).toBeGreaterThanOrEqual(8); // Sat + Sun for 4 weeks
    expect(d.sessions.length).toBeLessThanOrEqual(10);
    const times = d.sessions.map((s) => Date.parse(s.startsAt));
    expect(times).toEqual([...times].sort((x, y) => x - y));
    expect(d.venue).toMatchObject({ latitude: 27.7142, longitude: 85.3148 });
    expect(d.description).toContain('golden hour');
    expect(d.connectionsGoing).toEqual([]);

    await book(b, 'Heritage photo walk');
    const walk = await detail(a, 'Heritage photo walk');
    expect(walk.connectionsGoing).toEqual([{ userId: b.id, displayName: 'Bibek', photoUrl: null }]);
    expect(walk.goingCount).toBe(1);
    expect((await authed(a.token).get('/activities/999999')).status).toBe(404);
  });
});

describe('booking a free activity', () => {
  it('is confirmed at once and takes a place; once per session', async () => {
    const user = await makeUser();
    // A session more than a day away, so `canCancel` doesn't depend on the time the test runs.
    const later = await sessionMoreThanADayAway(user, 'Heritage photo walk');
    const res = await book(user, 'Heritage photo walk', {
      startsAt: later.startsAt,
      contactPhone: '+977 981-234 5678',
      notes: 'Bringing a film camera',
    });
    expect(res.status).toBe(201);
    expect(res.body.data.checkout).toBeNull();
    expect(res.body.data.booking).toMatchObject({
      reference: expect.stringMatching(/^BH-[A-Z2-9]{6}$/),
      status: 'CONFIRMED',
      amountNpr: 0,
      attendeeName: 'Asha',
      contactPhone: '+9779812345678',
      notes: 'Bringing a film camera',
      payment: null,
      canCancel: true,
      activity: { title: 'Heritage photo walk' },
    });
    const after = await detail(user, 'Heritage photo walk');
    expect(after.sessions.find((s) => s.startsAt === later.startsAt).spotsLeft).toBe(14);
    expect(after.myBookings).toHaveLength(1);

    const again = await book(user, 'Heritage photo walk', { startsAt: later.startsAt });
    expect(again.status).toBe(409);
    expect(again.body.error.code).toBe('ALREADY_BOOKED');
  });

  it('validates the session, method and consent', async () => {
    const user = await makeUser();
    const wrongTime = await book(user, 'Heritage photo walk', {
      startsAt: new Date(Date.now() + 86_400_000).toISOString(),
    });
    expect(wrongTime.body.error.code).toBe('INVALID_SESSION');
    expect((await book(user, 'Heritage photo walk', { method: 'WALLET' })).body.error.code).toBe(
      'INVALID_PAYMENT_METHOD',
    );
    expect((await book(user, 'Sunset trails', { method: 'FREE' })).body.error.code).toBe(
      'INVALID_PAYMENT_METHOD',
    );
    const noConsent = await book(user, 'Heritage photo walk', { consent: false });
    expect(noConsent.status).toBe(422);
    expect(noConsent.body.error.details[0].path).toBe('consent');
  });

  it('refuses a full session', async () => {
    await pool.query('UPDATE activities SET capacity = 1 WHERE title = ?', ['Sunset trails']);
    const first = await makeUser();
    const second = await makeUser();
    expect((await book(first, 'Sunset trails')).body.data.booking.status).toBe('PENDING_PAYMENT');
    const full = await book(second, 'Sunset trails');
    expect(full.status).toBe(409);
    expect(full.body.error.code).toBe('SESSION_FULL');
  });
});

describe('wallet and eSewa', () => {
  it('tops up through eSewa: signed form, then verified with eSewa, once', async () => {
    const user = await makeUser();
    expect((await authed(user.token).get('/me/wallet')).body.data).toEqual({
      balanceNpr: 0,
      paymentMode: 'TEST',
      transactions: [],
    });
    const res = await authed(user.token).post('/me/wallet/top-up').send({ amountNpr: 1000 });
    expect(res.status).toBe(201);
    const { payment, checkout } = res.body.data;
    expect(payment).toMatchObject({ purpose: 'TOP_UP', method: 'ESEWA', status: 'PENDING' });
    expect(checkout.formUrl).toBe('https://rc-epay.esewa.com.np/api/epay/main/v2/form');
    expect(checkout.testMode).toBe(true);
    expect(checkout.fields).toMatchObject({
      amount: '1000',
      total_amount: '1000',
      transaction_uuid: payment.transactionUuid,
      product_code: 'EPAYTEST',
      signed_field_names: 'total_amount,transaction_uuid,product_code',
      success_url: expect.stringMatching(/\/api\/v1\/payments\/esewa\/success$/),
    });
    expect(checkout.fields.signature).toBe(
      esewa.sign(
        `total_amount=1000,transaction_uuid=${payment.transactionUuid},product_code=EPAYTEST`,
      ),
    );

    // Back from eSewa before eSewa reports it complete: still pending.
    const early = await authed(user.token).post(`/me/payments/${payment.id}/verify`).send({});
    expect(early.body.data.status).toBe('PENDING');

    paidByEsewa(payment.transactionUuid, 1000);
    const data = successData(payment.transactionUuid, 1000);
    const done = await authed(user.token)
      .post(`/me/payments/${payment.id}/verify`)
      .send({ data, outcome: 'success' });
    expect(done.body.data).toMatchObject({ status: 'COMPLETE', providerRef: '0007G36' });
    await authed(user.token).post(`/me/payments/${payment.id}/verify`).send({ data });
    const wallet = (await authed(user.token).get('/me/wallet')).body.data;
    expect(wallet.balanceNpr).toBe(1000);
    expect(wallet.transactions).toEqual([
      expect.objectContaining({ type: 'TOP_UP', amountNpr: 1000, paymentId: payment.id }),
    ]);
    const tooSmall = await authed(user.token).post('/me/wallet/top-up').send({ amountNpr: 50 });
    expect(tooSmall.status).toBe(422);
  });

  it('pays from the wallet, and a cancelled booking is refunded there', async () => {
    const user = await makeUser();
    const poor = await book(user, 'Board games and momo', { method: 'WALLET' });
    expect(poor.status).toBe(409);
    expect(poor.body.error.code).toBe('INSUFFICIENT_BALANCE');

    const top = (await authed(user.token).post('/me/wallet/top-up').send({ amountNpr: 600 })).body
      .data.payment;
    paidByEsewa(top.transactionUuid, 600);
    await authed(user.token).post(`/me/payments/${top.id}/verify`).send({});

    // A session more than a day away, so it can still be cancelled.
    const later = (await detail(user, 'Board games and momo')).sessions.find(
      (s) => Date.parse(s.startsAt) - Date.now() > 25 * 3_600_000,
    );
    const res = await book(user, 'Board games and momo', {
      method: 'WALLET',
      startsAt: later.startsAt,
    });
    expect(res.status).toBe(201);
    expect(res.body.data.booking).toMatchObject({
      status: 'CONFIRMED',
      amountNpr: 500,
      canCancel: true,
      payment: { method: 'WALLET', status: 'COMPLETE' },
    });
    expect(await balance(user)).toBe(100);

    const cancelled = await authed(user.token).post(
      `/me/bookings/${res.body.data.booking.id}/cancel`,
    );
    expect(cancelled.body.data).toMatchObject({ status: 'CANCELLED', canCancel: false });
    expect(await balance(user)).toBe(600);
    const types = (await authed(user.token).get('/me/wallet')).body.data.transactions.map(
      (t) => `${t.type} ${t.amountNpr}`,
    );
    expect(types).toEqual(['REFUND 500', 'PAYMENT -500', 'TOP_UP 600']);
  });

  it('a confirmed booking can no longer be cancelled within 24 hours', async () => {
    const user = await makeUser();
    const { booking } = (await book(user, 'Heritage photo walk')).body.data;
    await pool.query(
      'UPDATE bookings SET starts_at = CURRENT_TIMESTAMP(3) + INTERVAL 2 HOUR WHERE id = ?',
      [booking.id],
    );
    const res = await authed(user.token).post(`/me/bookings/${booking.id}/cancel`);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('CANNOT_CANCEL');
  });

  it('eSewa booking: eSewa redirect confirms it; a failed one is cancelled', async () => {
    const user = await makeUser();
    const res = await book(user, 'Sunset trails');
    const { booking, checkout } = res.body.data;
    expect(booking).toMatchObject({
      status: 'PENDING_PAYMENT',
      payment: { method: 'ESEWA', status: 'PENDING' },
      holdExpiresAt: expect.any(String),
    });
    const uuid = checkout.fields.transaction_uuid;

    // A forged confirmation changes nothing.
    const forged = await request(app)
      .get('/api/v1/payments/esewa/success')
      .query({ data: successData(uuid, 300, { secret: 'not-the-key' }) });
    expect(forged.status).toBe(400);
    expect(forged.text).toContain('Payment not confirmed');

    // The real redirect, confirmed by eSewa's status API.
    paidByEsewa(uuid, 300);
    const page = await request(app)
      .get('/api/v1/payments/esewa/success')
      .query({ data: successData(uuid, 300) });
    expect(page.status).toBe(200);
    expect(page.text).toContain('Payment received');
    const after = await authed(user.token).get(`/me/bookings/${booking.id}`);
    expect(after.body.data).toMatchObject({
      status: 'CONFIRMED',
      payment: { status: 'COMPLETE', providerRef: '0007G36', paidAt: expect.any(String) },
    });

    // Another attempt that the payer abandons on eSewa.
    const other = await makeUser();
    const second = (await book(other, 'Sunset trails')).body.data;
    const failure = await request(app).get('/api/v1/payments/esewa/failure');
    expect(failure.status).toBe(200);
    const verified = await authed(other.token)
      .post(`/me/payments/${second.booking.payment.id}/verify`)
      .send({ outcome: 'failure' });
    expect(verified.body.data.status).toBe('FAILED');
    expect(
      (await authed(other.token).get(`/me/bookings/${second.booking.id}`)).body.data.status,
    ).toBe('CANCELLED');
  });

  it('refuses confirmations for another payment or the wrong amount', async () => {
    const user = await makeUser();
    const { booking, checkout } = (await book(user, 'Museum morning')).body.data;
    const uuid = checkout.fields.transaction_uuid;
    const wrong = await authed(user.token)
      .post(`/me/payments/${booking.payment.id}/verify`)
      .send({ data: successData('someone-else', 450) });
    expect(wrong.body.error.code).toBe('INVALID_PAYMENT_DATA');

    esewaStatus.set(uuid, { status: 'COMPLETE', total_amount: 1.0, ref_id: 'X' });
    const mismatch = await authed(user.token)
      .post(`/me/payments/${booking.payment.id}/verify`)
      .send({});
    expect(mismatch.status).toBe(409);
    expect(mismatch.body.error.code).toBe('PAYMENT_MISMATCH');

    const stranger = await makeUser();
    expect((await authed(stranger.token).get(`/me/payments/${booking.payment.id}`)).status).toBe(
      404,
    );
  });

  it('simulates an eSewa payment in test mode: booking confirmed, top-up credited, once', async () => {
    const user = await makeUser();
    const { booking } = (await book(user, 'Museum morning')).body.data;
    const res = await authed(user.token).post(`/me/payments/${booking.payment.id}/simulate`);
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ status: 'COMPLETE', providerRef: 'SIMULATED' });
    expect((await authed(user.token).get(`/me/bookings/${booking.id}`)).body.data.status).toBe(
      'CONFIRMED',
    );

    const top = (await authed(user.token).post('/me/wallet/top-up').send({ amountNpr: 500 })).body
      .data.payment;
    await authed(user.token).post(`/me/payments/${top.id}/simulate`);
    const again = await authed(user.token).post(`/me/payments/${top.id}/simulate`);
    expect(again.status).toBe(200);
    expect(await balance(user)).toBe(500);

    const stranger = await makeUser();
    expect((await authed(stranger.token).post(`/me/payments/${top.id}/simulate`)).status).toBe(404);
    expect((await authed('nope').post(`/me/payments/${top.id}/simulate`)).status).toBe(401);
  });

  it('refuses to simulate a failed payment, or any payment outside test mode', async () => {
    const user = await makeUser();
    const { booking } = (await book(user, 'Museum morning')).body.data;
    await authed(user.token)
      .post(`/me/payments/${booking.payment.id}/verify`)
      .send({ outcome: 'failure' });
    const failed = await authed(user.token).post(`/me/payments/${booking.payment.id}/simulate`);
    expect(failed.status).toBe(409);
    expect(failed.body.error.code).toBe('PAYMENT_NOT_PENDING');

    const top = (await authed(user.token).post('/me/wallet/top-up').send({ amountNpr: 500 })).body
      .data.payment;
    const live = jest.spyOn(esewa, 'isTestMode').mockReturnValue(false);
    try {
      const res = await authed(user.token).post(`/me/payments/${top.id}/simulate`);
      expect(res.status).toBe(403);
      expect(res.body.error.code).toBe('PAYMENT_SIMULATION_DISABLED');
    } finally {
      live.mockRestore();
    }
    expect(await balance(user)).toBe(0);
  });

  it('a payment completed after its hold ran out on a full session is refunded', async () => {
    await pool.query('UPDATE activities SET capacity = 1 WHERE title = ?', ['Sunset trails']);
    const slow = await makeUser();
    const { booking, checkout } = (await book(slow, 'Sunset trails')).body.data;
    await pool.query(
      'UPDATE bookings SET hold_expires_at = CURRENT_TIMESTAMP(3) - INTERVAL 1 MINUTE WHERE id = ?',
      [booking.id],
    );
    expect((await authed(slow.token).get(`/me/bookings/${booking.id}`)).body.data.status).toBe(
      'EXPIRED',
    );
    const quick = await makeUser();
    await authed(quick.token).post('/me/wallet/top-up').send({ amountNpr: 300 });
    const quickBooking = await book(quick, 'Sunset trails');
    expect(quickBooking.body.data.booking.status).toBe('PENDING_PAYMENT'); // took the place

    paidByEsewa(checkout.fields.transaction_uuid, 300);
    await authed(slow.token).post(`/me/payments/${booking.payment.id}/verify`).send({});
    expect((await authed(slow.token).get(`/me/bookings/${booking.id}`)).body.data.status).toBe(
      'CANCELLED',
    );
    expect(await balance(slow)).toBe(300);
  });
});

describe('/me/availability', () => {
  it('replaces the free slots and validates the days', async () => {
    const user = await makeUser();
    const today = nepalDate(new Date());
    const res = await authed(user.token)
      .put('/me/availability')
      .send({
        slots: [
          { date: today, part: 'EVENING' },
          { date: today, part: 'EVENING' },
          { date: today, part: 'MORNING' },
        ],
      });
    expect(res.status).toBe(200);
    expect(res.body.data.slots).toEqual([
      { date: today, part: 'MORNING' },
      { date: today, part: 'EVENING' },
    ]);
    const past = await authed(user.token)
      .put('/me/availability')
      .send({ slots: [{ date: '2020-01-01', part: 'MORNING' }] });
    expect(past.status).toBe(422);
    await authed(user.token).put('/me/availability').send({ slots: [] });
    expect((await authed(user.token).get('/me/availability')).body.data.slots).toEqual([]);
  });
});

describe('your data', () => {
  it('bookings, payments, wallet and availability are exported and deleted', async () => {
    const user = await makeUser();
    await book(user, 'Heritage photo walk');
    await authed(user.token).post('/me/wallet/top-up').send({ amountNpr: 200 });
    const exported = (await authed(user.token).get('/me/export')).body.data;
    expect(exported.bookings).toHaveLength(1);
    expect(exported.payments).toHaveLength(1);
    expect(exported.walletBalanceNpr).toBe(0);
    await pool.query('DELETE FROM users WHERE id = ?', [user.id]);
    const [rows] = await pool.query(
      'SELECT (SELECT COUNT(*) FROM bookings) AS b, (SELECT COUNT(*) FROM payments) AS p',
    );
    expect(rows[0]).toEqual({ b: 0, p: 0 });
  });
});
