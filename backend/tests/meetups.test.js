'use strict';

const { pool, closePool } = require('../src/config/db');
const { authed } = require('./helpers/auth');
const {
  makeUser,
  resetUsers,
  block,
  connectedPair,
  venueId,
  hoursFromNow,
} = require('./helpers/fixtures');
const { startRealtimeServer, nextEvent } = require('./helpers/socket');
const { nextStatus, allowedActions } = require('../src/modules/meetups/stateMachine');
const { buildShareText } = require('../src/modules/meetups/shareText');
const { runCheckinSweep } = require('../src/modules/meetups/checkin');

let rt;
beforeAll(async () => {
  rt = await startRealtimeServer();
});
beforeEach(async () => {
  await resetUsers();
});
afterEach(() => rt.disconnectAll());
afterAll(async () => {
  await rt.close();
  await closePool();
});

const propose = (user, connectionId, body) =>
  authed(user.token).post(`/connections/${connectionId}/meetups`).send(body);
const act = (user, meetupId, action) =>
  authed(user.token).patch(`/meetups/${meetupId}`).send({ action });
const setScheduled = (meetupId, minutesFromNow) =>
  pool.query(
    'UPDATE meetup_plans SET scheduled_at = CURRENT_TIMESTAMP(3) + INTERVAL ? MINUTE WHERE id = ?',
    [minutesFromNow, meetupId],
  );

async function proposedPlan(overrides = {}) {
  const pair = await connectedPair();
  const venue = await venueId('Garden of Dreams');
  const res = await propose(pair.a, pair.connectionId, {
    venueId: venue,
    scheduledAt: hoursFromNow(48),
    ...overrides,
  });
  if (res.status !== 201) throw new Error(`propose failed: ${res.status} ${res.text}`);
  return { ...pair, venue, plan: res.body.data };
}

async function acceptedPlan() {
  const ctx = await proposedPlan();
  await act(ctx.b, ctx.plan.id, 'ACCEPT');
  return ctx;
}

describe('state machine (unit)', () => {
  const now = new Date('2026-11-26T12:00:00Z');
  const future = '2026-11-27T12:00:00Z';
  const past = '2026-11-25T12:00:00Z';
  const plan = (status, scheduledAt = future) => ({
    status,
    proposed_by: 1,
    scheduled_at: scheduledAt,
  });
  const expectError = (fn, code) => expect(fn).toThrow(expect.objectContaining({ code }));

  it('allows exactly the documented transitions', () => {
    expect(nextStatus(plan('PROPOSED'), 'ACCEPT', 2, now)).toBe('ACCEPTED');
    expect(nextStatus(plan('PROPOSED'), 'DECLINE', 2, now)).toBe('DECLINED');
    expect(nextStatus(plan('PROPOSED'), 'CANCEL', 1, now)).toBe('CANCELLED');
    expect(nextStatus(plan('ACCEPTED'), 'CANCEL', 1, now)).toBe('CANCELLED');
    expect(nextStatus(plan('ACCEPTED'), 'CANCEL', 2, now)).toBe('CANCELLED');
    expect(nextStatus(plan('ACCEPTED', past), 'COMPLETE', 2, now)).toBe('COMPLETED');
  });

  it('rejects everything else with a reason', () => {
    for (const status of ['DECLINED', 'CANCELLED', 'COMPLETED']) {
      for (const action of ['ACCEPT', 'DECLINE', 'CANCEL', 'COMPLETE']) {
        expectError(() => nextStatus(plan(status, past), action, 2, now), 'INVALID_TRANSITION');
      }
    }
    expectError(() => nextStatus(plan('ACCEPTED'), 'ACCEPT', 2, now), 'INVALID_TRANSITION');
    expectError(() => nextStatus(plan('PROPOSED'), 'COMPLETE', 2, now), 'INVALID_TRANSITION');
    expectError(() => nextStatus(plan('PROPOSED'), 'ACCEPT', 1, now), 'NOT_ALLOWED'); // own proposal
    expectError(() => nextStatus(plan('PROPOSED'), 'DECLINE', 1, now), 'NOT_ALLOWED');
    expectError(() => nextStatus(plan('PROPOSED'), 'CANCEL', 2, now), 'NOT_ALLOWED'); // decline instead
    expectError(() => nextStatus(plan('PROPOSED', past), 'ACCEPT', 2, now), 'PLAN_EXPIRED');
    expectError(() => nextStatus(plan('ACCEPTED'), 'COMPLETE', 2, now), 'TOO_EARLY');
  });

  it('lists the buttons each person may press', () => {
    expect(allowedActions(plan('PROPOSED'), 1, now)).toEqual(['CANCEL']);
    expect(allowedActions(plan('PROPOSED'), 2, now)).toEqual(['ACCEPT', 'DECLINE']);
    expect(allowedActions(plan('ACCEPTED'), 2, now)).toEqual(['CANCEL']);
    expect(allowedActions(plan('ACCEPTED', past), 2, now)).toEqual(['CANCEL', 'COMPLETE']);
    expect(allowedActions(plan('COMPLETED', past), 2, now)).toEqual([]);
  });
});

describe('GET /venues', () => {
  it('lists the 25 public venues and filters by area, category and city', async () => {
    const user = await makeUser();
    const all = await authed(user.token).get('/venues');
    expect(all.status).toBe(200);
    expect(all.body.data).toHaveLength(25);
    expect(all.body.data[0]).toEqual({
      id: expect.any(Number),
      name: expect.any(String),
      category: expect.any(String),
      publicNote: expect.any(String),
      area: { id: expect.any(Number), name: expect.any(String), city: expect.any(String) },
    });

    const parks = await authed(user.token).get('/venues?category=PARK&city=Kathmandu');
    expect(parks.body.data.length).toBeGreaterThan(0);
    expect(parks.body.data.every((v) => v.category === 'PARK' && v.area.city === 'Kathmandu')).toBe(
      true,
    );

    const areaId = all.body.data[0].area.id;
    const inArea = await authed(user.token).get(`/venues?areaId=${areaId}`);
    expect(inArea.body.data.every((v) => v.area.id === areaId)).toBe(true);
  });

  it('hides inactive venues, validates filters and needs auth', async () => {
    const user = await makeUser();
    const id = await venueId('Garden of Dreams');
    await pool.query('UPDATE venues SET is_active = 0 WHERE id = ?', [id]);
    try {
      const res = await authed(user.token).get('/venues');
      expect(res.body.data.map((v) => v.id)).not.toContain(id);
    } finally {
      await pool.query('UPDATE venues SET is_active = 1 WHERE id = ?', [id]);
    }
    expect((await authed(user.token).get('/venues?category=BAR')).status).toBe(422);
    expect((await authed(user.token).get('/venues?areaId=x')).status).toBe(422);
    expect((await authed('nope').get('/venues')).status).toBe(401);
  });
});

describe('POST /connections/:id/meetups', () => {
  it('creates a proposal at a public venue and shows each side its buttons', async () => {
    const { a, b, plan, venue, connectionId } = await proposedPlan({
      note: `  Red jacket ${String.fromCharCode(7)} `,
    });
    expect(plan).toMatchObject({
      connectionId,
      proposedBy: a.id,
      proposedByMe: true,
      status: 'PROPOSED',
      note: 'Red jacket',
      parentPlanId: null,
      allowedActions: ['CANCEL'],
      venue: {
        id: venue,
        name: 'Garden of Dreams',
        category: 'PARK',
        area: { name: 'Thamel', city: 'Kathmandu' },
      },
    });
    const theirs = await authed(b.token).get(`/meetups/${plan.id}`);
    expect(theirs.body.data).toMatchObject({
      proposedByMe: false,
      allowedActions: ['ACCEPT', 'DECLINE'],
    });
  });

  it.each([
    ['in the past', { scheduledAt: hoursFromNow(-1) }, 'scheduledAt'],
    [
      'less than 15 minutes ahead',
      { scheduledAt: new Date(Date.now() + 5 * 60_000).toISOString() },
      'scheduledAt',
    ],
    ['more than 90 days ahead', { scheduledAt: hoursFromNow(24 * 91) }, 'scheduledAt'],
    ['without a time zone', { scheduledAt: '2030-01-01T10:00:00' }, 'scheduledAt'],
    ['a note over 300 characters', { note: 'x'.repeat(301) }, 'note'],
    ['a free-text address instead of a venue', { address: 'My flat, Lalitpur' }, ''],
  ])('rejects a plan %s', async (_label, override, field) => {
    const { a, connectionId } = await connectedPair();
    const res = await propose(a, connectionId, {
      venueId: await venueId(),
      scheduledAt: hoursFromNow(24),
      ...override,
    });
    expect(res.status).toBe(422);
    expect(res.body.error.details.map((d) => d.path)).toContain(field);
  });

  it('rejects unknown venues, outsiders and blocked pairs', async () => {
    const { a, b, connectionId } = await connectedPair();
    const unknown = await propose(a, connectionId, {
      venueId: 999999,
      scheduledAt: hoursFromNow(24),
    });
    expect(unknown.status).toBe(422);
    expect(unknown.body.error.code).toBe('UNKNOWN_VENUE');

    const outsider = await makeUser();
    const res = await propose(outsider, connectionId, {
      venueId: await venueId(),
      scheduledAt: hoursFromNow(24),
    });
    expect(res.status).toBe(404);

    await block(b.id, a.id);
    const blocked = await propose(a, connectionId, {
      venueId: await venueId(),
      scheduledAt: hoursFromNow(24),
    });
    expect(blocked.status).toBe(404);
  });

  it('allows one open proposal per chat; "propose a change" replaces it', async () => {
    const { a, b, connectionId, plan } = await proposedPlan();
    const second = await propose(a, connectionId, {
      venueId: await venueId(),
      scheduledAt: hoursFromNow(30),
    });
    expect(second.status).toBe(409);
    expect(second.body.error.code).toBe('PLAN_PENDING');

    // b answers with a counter-proposal: a's plan is declined, b's new plan links to it
    const counter = await propose(b, connectionId, {
      venueId: await venueId('Kaiser Library'),
      scheduledAt: hoursFromNow(50),
      replacesPlanId: plan.id,
    });
    expect(counter.status).toBe(201);
    expect(counter.body.data).toMatchObject({
      parentPlanId: plan.id,
      status: 'PROPOSED',
      proposedBy: b.id,
    });
    expect((await authed(a.token).get(`/meetups/${plan.id}`)).body.data.status).toBe('DECLINED');

    // b changes their own proposal: the old one is withdrawn (CANCELLED)
    const edit = await propose(b, connectionId, {
      venueId: await venueId(),
      scheduledAt: hoursFromNow(52),
      replacesPlanId: counter.body.data.id,
    });
    expect(edit.status).toBe(201);
    expect((await authed(b.token).get(`/meetups/${counter.body.data.id}`)).body.data.status).toBe(
      'CANCELLED',
    );

    const wrong = await propose(a, connectionId, {
      venueId: await venueId(),
      scheduledAt: hoursFromNow(53),
      replacesPlanId: plan.id, // no longer the open one
    });
    expect(wrong.status).toBe(409);
    expect(wrong.body.error.code).toBe('PLAN_NOT_REPLACEABLE');
  });

  it('pushes meetup:updated to the other person with their own buttons', async () => {
    const { a, b, connectionId } = await connectedPair();
    const bSocket = await rt.connect(b.token);
    const update = nextEvent(bSocket, 'meetup:updated');
    await propose(a, connectionId, { venueId: await venueId(), scheduledAt: hoursFromNow(24) });
    expect(await update).toMatchObject({
      status: 'PROPOSED',
      proposedByMe: false,
      allowedActions: ['ACCEPT', 'DECLINE'],
    });
  });
});

describe('PATCH /meetups/:id (lifecycle over HTTP)', () => {
  it('accept → complete (after the time), with every wrong step refused', async () => {
    const { a, b, plan } = await proposedPlan();
    expect((await act(a, plan.id, 'ACCEPT')).body.error.code).toBe('NOT_ALLOWED');

    const accepted = await act(b, plan.id, 'ACCEPT');
    expect(accepted.status).toBe(200);
    expect(accepted.body.data).toMatchObject({ status: 'ACCEPTED', allowedActions: ['CANCEL'] });
    expect(accepted.body.data.respondedAt).not.toBeNull();

    expect((await act(b, plan.id, 'ACCEPT')).body.error.code).toBe('INVALID_TRANSITION');
    const early = await act(a, plan.id, 'COMPLETE');
    expect(early.status).toBe(409);
    expect(early.body.error.code).toBe('TOO_EARLY');

    await setScheduled(plan.id, -30);
    const done = await act(a, plan.id, 'COMPLETE');
    expect(done.body.data.status).toBe('COMPLETED');
    expect((await act(b, plan.id, 'CANCEL')).body.error.code).toBe('INVALID_TRANSITION');
  });

  it('decline, withdraw and cancel-after-accept', async () => {
    const declined = await proposedPlan();
    expect((await act(declined.b, declined.plan.id, 'DECLINE')).body.data.status).toBe('DECLINED');

    const withdrawn = await proposedPlan();
    expect((await act(withdrawn.b, withdrawn.plan.id, 'CANCEL')).body.error.code).toBe(
      'NOT_ALLOWED',
    );
    expect((await act(withdrawn.a, withdrawn.plan.id, 'CANCEL')).body.data.status).toBe(
      'CANCELLED',
    );

    const accepted = await acceptedPlan();
    expect((await act(accepted.b, accepted.plan.id, 'CANCEL')).body.data.status).toBe('CANCELLED');
  });

  it('refuses to accept a plan whose time has passed', async () => {
    const { b, plan } = await proposedPlan();
    await setScheduled(plan.id, -5);
    const res = await act(b, plan.id, 'ACCEPT');
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('PLAN_EXPIRED');
  });

  it('is 404 for outsiders and validates the action', async () => {
    const { a, plan } = await proposedPlan();
    const outsider = await makeUser();
    expect((await act(outsider, plan.id, 'DECLINE')).status).toBe(404);
    expect((await authed(outsider.token).get(`/meetups/${plan.id}`)).status).toBe(404);
    expect((await act(a, plan.id, 'RESCHEDULE')).status).toBe(422);
    expect((await authed(a.token).patch('/meetups/abc').send({ action: 'CANCEL' })).status).toBe(
      422,
    );
  });
});

describe('listing plans', () => {
  it('per connection for both users, and across chats for the Plans tab', async () => {
    const { a, b, connectionId, plan } = await acceptedPlan();
    const forConnection = await authed(b.token).get(`/connections/${connectionId}/meetups`);
    expect(forConnection.body.data.map((p) => p.id)).toEqual([plan.id]);

    const mine = await authed(a.token).get('/meetups?status=PROPOSED,ACCEPTED');
    expect(mine.body.data).toHaveLength(1);
    expect(mine.body.data[0]).toMatchObject({
      id: plan.id,
      otherUser: { userId: b.id, displayName: 'Bibek' },
    });

    expect((await authed(a.token).get('/meetups?status=COMPLETED')).body.data).toEqual([]);
    expect((await authed(a.token).get('/meetups?status=MAYBE')).status).toBe(422);
  });

  it('cancels open plans when the connection ends', async () => {
    const { a, connectionId, plan } = await acceptedPlan();
    await authed(a.token).delete(`/connections/${connectionId}`);
    const [rows] = await pool.query('SELECT status FROM meetup_plans WHERE id = ?', [plan.id]);
    expect(rows[0].status).toBe('CANCELLED');
    expect((await authed(a.token).get('/meetups')).body.data).toEqual([]);
  });
});

describe('GET /meetups/:id/share-text', () => {
  it('returns a plain-text summary of an accepted plan for a trusted contact', async () => {
    const { a, plan } = await acceptedPlan();
    const res = await authed(a.token).get(`/meetups/${plan.id}/share-text`);
    expect(res.status).toBe(200);
    expect(res.headers['content-type']).toBe('text/plain; charset=utf-8');
    expect(res.text).toContain('Meeting: Bibek, someone I met on BHET');
    expect(res.text).toContain('Where: Garden of Dreams, Thamel, Kathmandu (public park)');
    expect(res.text).toMatch(/When: \w+, \d+ \w+ \d{4} at \d{1,2}:\d{2} (am|pm) GMT\+5:45/);
    expect(res.text).toContain('Shared by Asha.');
    expect(res.text).not.toMatch(/@|latitude|longitude|http/i);
  });

  it('is only available for accepted plans, and only to the two people', async () => {
    const { a, plan } = await proposedPlan();
    const res = await authed(a.token).get(`/meetups/${plan.id}/share-text`);
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('SHARE_NOT_AVAILABLE');
    const outsider = await makeUser();
    expect((await authed(outsider.token).get(`/meetups/${plan.id}/share-text`)).status).toBe(404);
  });

  it('formats the time in the configured time zone (unit)', () => {
    const text = buildShareText({
      sharerName: 'Asha',
      partnerName: 'Bibek',
      venue: {
        name: 'Himalayan Java Coffee, Thamel',
        category: 'CAFE',
        areaName: 'Thamel',
        city: 'Kathmandu',
      },
      scheduledAt: '2026-11-28T10:15:00Z',
      note: 'Window seat',
      timeZone: 'Asia/Kathmandu',
    });
    expect(text).toBe(
      [
        'BHET meetup plan (shared for safety)',
        'Meeting: Bibek, someone I met on BHET',
        'Where: Himalayan Java Coffee, Thamel, Kathmandu (public cafe)',
        'When: Saturday, 28 November 2026 at 4:00 pm GMT+5:45',
        'Note: Window seat',
        'Shared by Asha. BHET never shares live location.',
      ].join('\n'),
    );
  });
});

describe('safety check-in sweep', () => {
  it('asks both people once, 60 minutes after an accepted meetup starts', async () => {
    const { a, b, plan } = await acceptedPlan();
    const aSocket = await rt.connect(a.token);
    const bSocket = await rt.connect(b.token);

    await setScheduled(plan.id, -30);
    expect(await runCheckinSweep()).toBe(0); // too early

    await setScheduled(plan.id, -61);
    const atA = nextEvent(aSocket, 'meetup:checkin');
    const atB = nextEvent(bSocket, 'meetup:checkin');
    expect(await runCheckinSweep()).toBe(1);
    expect(await atA).toEqual({ meetupId: plan.id, connectionId: plan.connectionId });
    await atB;

    const [rows] = await pool.query('SELECT checkin_sent_at FROM meetup_plans WHERE id = ?', [
      plan.id,
    ]);
    expect(rows[0].checkin_sent_at).not.toBeNull();
    expect(await runCheckinSweep()).toBe(0); // only once
  });

  it('skips proposals that were never accepted and old meetups', async () => {
    const pending = await proposedPlan();
    await setScheduled(pending.plan.id, -90);
    const old = await acceptedPlan();
    await setScheduled(old.plan.id, -60 * 25);
    expect(await runCheckinSweep()).toBe(0);
  });
});
