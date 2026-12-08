'use strict';

const { pool, closePool } = require('../src/config/db');
const { nepalWeekday, nepalClock } = require('../src/utils/nepalTime');
const { authed } = require('./helpers/auth');
const { makeUser, makeAdmin, resetUsers, venueId } = require('./helpers/fixtures');

const ALL_WEEK = [1, 2, 3, 4, 5, 6, 7].map((weekday) => ({ weekday, startTime: '10:00' }));

async function cleanUp() {
  await resetUsers(); // cascades to bookings, which would otherwise pin the test activities
  await pool.query("DELETE FROM activities WHERE title LIKE 'Test %'");
}
beforeEach(cleanUp);
afterAll(async () => {
  await cleanUp();
  await closePool();
});

async function newActivity(overrides = {}) {
  return {
    title: 'Test pottery evening',
    summary: 'Make a bowl, keep the bowl.',
    description: 'A beginner pottery class in a small group. Clay and aprons provided.',
    category: 'CULTURE',
    hostName: 'BHET Community',
    venueId: await venueId(),
    priceNpr: 0,
    capacity: 3,
    durationMinutes: 90,
    schedules: ALL_WEEK,
    ...overrides,
  };
}

async function create(admin, overrides) {
  const res = await authed(admin.token)
    .post('/admin/activities')
    .send(await newActivity(overrides));
  expect(res.status).toBe(201);
  return res.body.data;
}

/** Books the first session of an activity for a new user; returns { user, startsAt }. */
async function bookFirstSession(activityId) {
  const user = await makeUser();
  const detail = await authed(user.token).get(`/activities/${activityId}`);
  const startsAt = detail.body.data.sessions[0].startsAt;
  const res = await authed(user.token)
    .post(`/activities/${activityId}/bookings`)
    .send({ startsAt, attendeeName: 'Asha', consent: true, method: 'FREE' });
  expect(res.status).toBe(201);
  return { user, startsAt: new Date(startsAt) };
}

describe('access', () => {
  it('needs an admin role on every activity route', async () => {
    const user = await makeUser();
    const calls = [
      (api) => api.get('/admin/activities'),
      (api) => api.post('/admin/activities').send({}),
      (api) => api.get('/admin/activities/1'),
      (api) => api.patch('/admin/activities/1').send({ capacity: 5 }),
      (api) => api.delete('/admin/activities/1'),
    ];
    for (const call of calls) {
      const res = await call(authed(user.token));
      expect(res.status).toBe(403);
      expect(res.body.error.code).toBe('ADMIN_ONLY');
      expect((await call(authed('nope'))).status).toBe(401);
    }
  });
});

describe('POST /admin/activities', () => {
  it('creates an activity people can see and book, and audits it', async () => {
    const admin = await makeAdmin();
    const created = await create(admin, {
      schedules: [
        { weekday: 6, startTime: '16:30' },
        { weekday: 2, startTime: '09:00' },
      ],
      priceNpr: 400,
      imageKey: 'pottery',
    });
    expect(created).toMatchObject({
      title: 'Test pottery evening',
      category: 'CULTURE',
      priceNpr: 400,
      capacity: 3,
      durationMinutes: 90,
      imageKey: 'pottery',
      isActive: true,
      schedules: [
        { weekday: 2, startTime: '09:00' },
        { weekday: 6, startTime: '16:30' },
      ],
      upcomingPlacesTaken: 0,
      totalBookings: 0,
      canDelete: true,
    });
    expect(created.venue.id).toBe(await venueId());

    const user = await makeUser();
    const list = await authed(user.token).get('/activities');
    expect(list.body.data.map((a) => a.id)).toContain(created.id);
    const detail = await authed(user.token).get(`/activities/${created.id}`);
    for (const s of detail.body.data.sessions) {
      const at = new Date(s.startsAt);
      expect([
        [2, '09:00'],
        [6, '16:30'],
      ]).toContainEqual([nepalWeekday(at), nepalClock(at)]);
    }

    const [audit] = await pool.query(
      "SELECT actor_id, entity FROM audit_log WHERE action = 'ACTIVITY_CREATE' AND entity_id = ?",
      [created.id],
    );
    expect(audit).toEqual([{ actor_id: admin.id, entity: 'activity' }]);
  });

  it('can start inactive, hidden from people', async () => {
    const admin = await makeAdmin();
    const created = await create(admin, { isActive: false });
    const user = await makeUser();
    expect((await authed(user.token).get(`/activities/${created.id}`)).status).toBe(404);
  });

  it.each([
    ['a bad start time', { schedules: [{ weekday: 1, startTime: '25:00' }] }],
    ['a weekday out of range', { schedules: [{ weekday: 8, startTime: '10:00' }] }],
    [
      'the same time twice',
      {
        schedules: [
          { weekday: 1, startTime: '10:00' },
          { weekday: 1, startTime: '10:00' },
        ],
      },
    ],
    ['no schedule', { schedules: [] }],
    ['a negative price', { priceNpr: -1 }],
    ['zero capacity', { capacity: 0 }],
    ['an unknown category', { category: 'PARTY' }],
    ['a blank title', { title: '   ' }],
    ['an unknown field', { secret: 1 }],
  ])('rejects %s', async (_label, overrides) => {
    const admin = await makeAdmin();
    const res = await authed(admin.token)
      .post('/admin/activities')
      .send(await newActivity(overrides));
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });

  it('needs an active venue and a unique title', async () => {
    const admin = await makeAdmin();
    let res = await authed(admin.token)
      .post('/admin/activities')
      .send(await newActivity({ venueId: 999999 }));
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('INVALID_VENUE');

    res = await authed(admin.token)
      .post('/admin/activities')
      .send(await newActivity({ title: 'Sunset trails' }));
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('ACTIVITY_TITLE_TAKEN');
  });
});

describe('GET /admin/activities', () => {
  it('lists active and inactive activities, with filters', async () => {
    const admin = await makeAdmin();
    const off = await create(admin, { title: 'Test closed', isActive: false });

    const all = await authed(admin.token).get('/admin/activities');
    expect(all.status).toBe(200);
    const titles = all.body.data.map((a) => a.title);
    expect(titles).toEqual(expect.arrayContaining(['Sunset trails', 'Test closed']));
    const seeded = all.body.data.find((a) => a.title === 'Sunset trails');
    expect(seeded.schedules.length).toBeGreaterThan(0);

    const inactive = await authed(admin.token).get('/admin/activities?status=INACTIVE');
    expect(inactive.body.data.map((a) => a.id)).toEqual([off.id]);

    const games = await authed(admin.token).get('/admin/activities?category=GAMES');
    expect(games.body.data.every((a) => a.category === 'GAMES')).toBe(true);

    const one = await authed(admin.token).get(`/admin/activities/${off.id}`);
    expect(one.body.data).toMatchObject({ id: off.id, isActive: false });
    expect((await authed(admin.token).get('/admin/activities/999999')).status).toBe(404);
  });
});

describe('PATCH /admin/activities/:id', () => {
  it('changes fields and replaces the schedule', async () => {
    const admin = await makeAdmin();
    const created = await create(admin);
    const res = await authed(admin.token)
      .patch(`/admin/activities/${created.id}`)
      .send({ priceNpr: 250, imageKey: null, schedules: [{ weekday: 3, startTime: '18:00' }] });
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({
      priceNpr: 250,
      imageKey: null,
      title: 'Test pottery evening',
      schedules: [{ weekday: 3, startTime: '18:00' }],
    });
  });

  it('deactivating hides an activity and stops bookings; reactivating brings it back', async () => {
    const admin = await makeAdmin();
    const created = await create(admin);
    const user = await makeUser();
    const startsAt = (await authed(user.token).get(`/activities/${created.id}`)).body.data
      .sessions[0].startsAt;

    await authed(admin.token).patch(`/admin/activities/${created.id}`).send({ isActive: false });
    const list = await authed(user.token).get('/activities');
    expect(list.body.data.map((a) => a.id)).not.toContain(created.id);
    const book = await authed(user.token)
      .post(`/activities/${created.id}/bookings`)
      .send({ startsAt, attendeeName: 'Asha', consent: true, method: 'FREE' });
    expect(book.status).toBe(404);

    await authed(admin.token).patch(`/admin/activities/${created.id}`).send({ isActive: true });
    expect((await authed(user.token).get(`/activities/${created.id}`)).status).toBe(200);
  });

  it('protects places people already hold', async () => {
    const admin = await makeAdmin();
    const created = await create(admin);
    const first = await bookFirstSession(created.id);
    await bookFirstSession(created.id);
    const bookedDay = nepalWeekday(first.startsAt);
    const patch = (body) => authed(admin.token).patch(`/admin/activities/${created.id}`).send(body);

    let res = await patch({ capacity: 1 });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('CAPACITY_BELOW_BOOKINGS');
    expect((await patch({ capacity: 2 })).status).toBe(200);

    res = await patch({ schedules: ALL_WEEK.filter((s) => s.weekday !== bookedDay) });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('SESSION_HAS_BOOKINGS');
    res = await patch({ schedules: [{ weekday: bookedDay, startTime: '10:00' }] });
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ upcomingPlacesTaken: 2, totalBookings: 2 });

    // Deactivating is allowed: the booking keeps its session.
    expect((await patch({ isActive: false })).status).toBe(200);
    const mine = await authed(first.user.token).get('/me/bookings');
    expect(mine.body.data[0]).toMatchObject({ status: 'CONFIRMED' });
  });

  it('rejects an empty change, a taken title and an unknown activity', async () => {
    const admin = await makeAdmin();
    const created = await create(admin);
    let res = await authed(admin.token).patch(`/admin/activities/${created.id}`).send({});
    expect(res.status).toBe(422);
    res = await authed(admin.token)
      .patch(`/admin/activities/${created.id}`)
      .send({ title: 'Sunset trails' });
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('ACTIVITY_TITLE_TAKEN');
    res = await authed(admin.token).patch('/admin/activities/999999').send({ capacity: 4 });
    expect(res.status).toBe(404);
    expect(res.body.error.code).toBe('ACTIVITY_NOT_FOUND');
  });
});

describe('DELETE /admin/activities/:id', () => {
  it('deletes an activity nobody booked, and audits it', async () => {
    const admin = await makeAdmin();
    const created = await create(admin);
    const res = await authed(admin.token).delete(`/admin/activities/${created.id}`);
    expect(res.status).toBe(204);
    expect((await authed(admin.token).get(`/admin/activities/${created.id}`)).status).toBe(404);
    const [schedules] = await pool.query(
      'SELECT id FROM activity_schedules WHERE activity_id = ?',
      [created.id],
    );
    expect(schedules).toEqual([]);
    const [audit] = await pool.query(
      "SELECT actor_id FROM audit_log WHERE action = 'ACTIVITY_DELETE' AND entity_id = ?",
      [created.id],
    );
    expect(audit).toEqual([{ actor_id: admin.id }]);
  });

  it('keeps a booked activity (deactivate it instead)', async () => {
    const admin = await makeAdmin();
    const created = await create(admin);
    await bookFirstSession(created.id);
    const res = await authed(admin.token).delete(`/admin/activities/${created.id}`);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('ACTIVITY_HAS_BOOKINGS');
    const one = await authed(admin.token).get(`/admin/activities/${created.id}`);
    expect(one.body.data.canDelete).toBe(false);
  });
});
