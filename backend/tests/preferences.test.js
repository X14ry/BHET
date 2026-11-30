'use strict';

const { pool, closePool } = require('../src/config/db');
const { captureOtpCodes, createSession, authed } = require('./helpers/auth');

beforeAll(() => {
  captureOtpCodes();
});

afterAll(async () => {
  jest.restoreAllMocks();
  await closePool();
});

describe('GET /me/preferences', () => {
  it('returns defaults before anything is saved, matching the own intention when set', async () => {
    const api = authed((await createSession()).accessToken);
    const before = await api.get('/me/preferences');
    expect(before.status).toBe(200);
    expect(before.body.data).toEqual({
      intentionFilter: 'ANY',
      ageMin: 18,
      ageMax: 99,
      maxDistanceKm: null,
      showGender: null,
      isDefault: true,
    });

    await api.put('/me/profile').send({ intention: 'DATING' });
    const after = await api.get('/me/preferences');
    expect(after.body.data.intentionFilter).toBe('DATING');
    expect(after.body.data.isDefault).toBe(true);
  });
});

describe('PUT /me/preferences', () => {
  it('saves and merges partial updates', async () => {
    const session = await createSession();
    const api = authed(session.accessToken);
    const first = await api.put('/me/preferences').send({
      intentionFilter: 'FRIENDS',
      ageMin: 21,
      ageMax: 30,
      maxDistanceKm: 10,
      showGender: ['WOMAN', 'NON_BINARY'],
    });
    expect(first.status).toBe(200);
    expect(first.body.data).toEqual({
      intentionFilter: 'FRIENDS',
      ageMin: 21,
      ageMax: 30,
      maxDistanceKm: 10,
      showGender: ['WOMAN', 'NON_BINARY'],
      isDefault: false,
    });

    const second = await api.put('/me/preferences').send({ maxDistanceKm: null, showGender: null });
    expect(second.body.data).toMatchObject({
      ageMin: 21,
      ageMax: 30,
      maxDistanceKm: null,
      showGender: null,
    });

    const [rows] = await pool.query(
      'SELECT age_min, show_gender FROM discovery_preferences WHERE user_id = ?',
      [session.userId],
    );
    expect(rows[0]).toEqual({ age_min: 21, show_gender: null });
  });

  it('checks ageMin <= ageMax against the saved values too', async () => {
    const api = authed((await createSession()).accessToken);
    await api.put('/me/preferences').send({ ageMin: 25, ageMax: 30 });
    const res = await api.put('/me/preferences').send({ ageMax: 24 });
    expect(res.status).toBe(422);
    expect(res.body.error.details).toEqual([
      { path: 'ageMax', message: 'ageMax must be greater than or equal to ageMin' },
    ]);
  });

  it.each([
    ['age below 18', { ageMin: 17 }, 'ageMin'],
    ['age above 99', { ageMax: 100 }, 'ageMax'],
    ['distance not a band', { maxDistanceKm: 7 }, 'maxDistanceKm'],
    ['unknown intention', { intentionFilter: 'BOTH' }, 'intentionFilter'],
    ['empty gender list', { showGender: [] }, 'showGender'],
    ['unknown gender', { showGender: ['ROBOT'] }, 'showGender'],
    ['duplicate gender', { showGender: ['MAN', 'MAN'] }, 'showGender'],
    ['unknown key', { distance: 5 }, ''],
  ])('returns 422 for %s', async (_label, body, field) => {
    const api = authed((await createSession()).accessToken);
    const res = await api.put('/me/preferences').send(body);
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
    expect(res.body.error.details.map((d) => d.path.split('.')[0])).toContain(field);
  });
});

describe('/me/device-token', () => {
  const tokenRows = async (fcmToken) => {
    const [rows] = await pool.query(
      'SELECT user_id, platform FROM device_tokens WHERE fcm_token = ?',
      [fcmToken],
    );
    return rows;
  };

  it('registers a token idempotently and moves it to the latest account on that device', async () => {
    const alice = await createSession();
    const bob = await createSession();
    const fcmToken = `fcm-${Date.now()}:APA91b-test_token`;

    expect(
      (
        await authed(alice.accessToken)
          .post('/me/device-token')
          .send({ fcmToken, platform: 'ANDROID' })
      ).status,
    ).toBe(204);
    await authed(alice.accessToken)
      .post('/me/device-token')
      .send({ fcmToken, platform: 'ANDROID' });
    expect(await tokenRows(fcmToken)).toEqual([{ user_id: alice.userId, platform: 'ANDROID' }]);

    await authed(bob.accessToken).post('/me/device-token').send({ fcmToken, platform: 'ANDROID' });
    expect(await tokenRows(fcmToken)).toEqual([{ user_id: bob.userId, platform: 'ANDROID' }]);
  });

  it("deletes only the caller's own token, or all of them without a body", async () => {
    const alice = await createSession();
    const bob = await createSession();
    const shared = `fcm-${Date.now()}-alice`;
    await authed(alice.accessToken)
      .post('/me/device-token')
      .send({ fcmToken: shared, platform: 'IOS' });

    const other = await authed(bob.accessToken)
      .delete('/me/device-token')
      .send({ fcmToken: shared });
    expect(other.status).toBe(204);
    expect(await tokenRows(shared)).toHaveLength(1);

    await authed(alice.accessToken)
      .post('/me/device-token')
      .send({ fcmToken: `${shared}-2`, platform: 'WEB' });
    const all = await authed(alice.accessToken).delete('/me/device-token');
    expect(all.status).toBe(204);
    const [rows] = await pool.query('SELECT COUNT(*) AS n FROM device_tokens WHERE user_id = ?', [
      alice.userId,
    ]);
    expect(rows[0].n).toBe(0);
  });

  it('validates the token and platform', async () => {
    const api = authed((await createSession()).accessToken);
    const badPlatform = await api
      .post('/me/device-token')
      .send({ fcmToken: 'abc', platform: 'NOKIA' });
    expect(badPlatform.status).toBe(422);
    const spaces = await api
      .post('/me/device-token')
      .send({ fcmToken: 'a b', platform: 'ANDROID' });
    expect(spaces.status).toBe(422);
    const long = await api
      .post('/me/device-token')
      .send({ fcmToken: 'x'.repeat(513), platform: 'ANDROID' });
    expect(long.status).toBe(422);
  });
});
