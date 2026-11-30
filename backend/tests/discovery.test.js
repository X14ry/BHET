'use strict';

const { pool, closePool } = require('../src/config/db');
const { env } = require('../src/config/env');
const { authed } = require('./helpers/auth');
const { makeUser, resetUsers, block, addPhoto } = require('./helpers/fixtures');
const { buildWhyShown } = require('../src/modules/discovery/whyShown');
const { encodeCursor } = require('../src/modules/discovery/service');

beforeEach(async () => {
  await resetUsers();
});

afterAll(async () => {
  await closePool();
});

async function discover(token, query = '') {
  const res = await authed(token).get(`/discovery${query}`);
  if (res.status !== 200) throw new Error(`discovery failed: ${res.status} ${res.text}`);
  return res.body;
}

const ids = (body) => body.data.map((card) => card.userId);

describe('GET /discovery: access', () => {
  it('requires authentication', async () => {
    const res = await authed('nope').get('/discovery');
    expect(res.status).toBe(401);
  });

  it('requires a complete profile (409 PROFILE_INCOMPLETE)', async () => {
    const viewer = await makeUser({ complete: false });
    const res = await authed(viewer.token).get('/discovery');
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('PROFILE_INCOMPLETE');
  });

  it.each(['?limit=0', '?limit=21', '?limit=abc'])('validates %s', async (query) => {
    const viewer = await makeUser();
    const res = await authed(viewer.token).get(`/discovery${query}`);
    expect(res.status).toBe(422);
  });

  it.each([
    'not-base64-json!!',
    Buffer.from('[1,2]').toString('base64url'),
    Buffer.from('{"a":1}').toString('base64url'),
  ])('rejects a tampered cursor %s', async (cursor) => {
    const viewer = await makeUser();
    const res = await authed(viewer.token).get(`/discovery?cursor=${cursor}`);
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('INVALID_CURSOR');
  });
});

describe('GET /discovery: card contents and privacy', () => {
  it('returns the documented card and nothing private', async () => {
    const viewer = await makeUser({ interests: ['Hiking', 'Music', 'Coffee', 'Reading'] });
    const candidate = await makeUser({
      displayName: 'Bipana',
      age: 27,
      area: 'Pulchowk',
      bio: 'Coffee and mountains.',
      interests: ['Music', 'Hiking', 'Dance'],
    });
    await addPhoto(candidate.id, 1);

    const body = await discover(viewer.token);
    expect(body.meta).toEqual({ nextCursor: null });
    expect(body.data).toEqual([
      {
        userId: candidate.id,
        displayName: 'Bipana',
        age: 27,
        intention: 'FRIENDS',
        areaLabel: 'Pulchowk, Lalitpur',
        distanceBand: 'Within 5 km',
        photos: [
          {
            id: expect.any(Number),
            url: expect.stringMatching(new RegExp(`^${env.PUBLIC_BASE_URL}/uploads/`)),
            position: 1,
          },
        ],
        bio: 'Coffee and mountains.',
        sharedInterests: [
          { id: expect.any(Number), name: 'Hiking' },
          { id: expect.any(Number), name: 'Music' },
        ],
        whyShown: 'You both chose Friends. You share Hiking and Music. You are both in Lalitpur.',
      },
    ]);
    const text = JSON.stringify(body);
    expect(text).not.toMatch(/email|date_?of_?birth|latitude|longitude|areaId|password/i);
  });

  it('shows only the city when the candidate turned off area visibility', async () => {
    const viewer = await makeUser();
    await makeUser({ area: 'Pulchowk', showArea: false });
    const body = await discover(viewer.token);
    expect(body.data[0].areaLabel).toBe('Lalitpur');
  });

  it('labels distance bands from area centroids', async () => {
    const viewer = await makeUser({ area: 'Jawalakhel' });
    const near = await makeUser({ area: 'Pulchowk' }); // 0.7 km
    const ten = await makeUser({ area: 'Boudha' }); // 7.2 km
    const twentyFive = await makeUser({ area: 'Taumadhi' }); // 11.4 km
    const far = await makeUser({ area: 'Lakeside' }); // 146 km
    const body = await discover(viewer.token);
    const band = Object.fromEntries(body.data.map((c) => [c.userId, c.distanceBand]));
    expect(band).toEqual({
      [near.id]: 'Within 5 km',
      [ten.id]: 'Within 10 km',
      [twentyFive.id]: 'Within 25 km',
      [far.id]: 'More than 50 km away',
    });
  });
});

describe('GET /discovery: who is excluded', () => {
  it('excludes self, incomplete, suspended, deleted and unverified users', async () => {
    const viewer = await makeUser();
    const ok = await makeUser();
    await makeUser({ complete: false });
    await makeUser({ status: 'SUSPENDED' });
    await makeUser({ status: 'DELETED' });
    await makeUser({ verified: false });
    expect(ids(await discover(viewer.token))).toEqual([ok.id]);
  });

  it('excludes users blocked in either direction', async () => {
    const viewer = await makeUser();
    const blockedByViewer = await makeUser();
    const blockedViewer = await makeUser();
    const ok = await makeUser();
    await block(viewer.id, blockedByViewer.id);
    await block(blockedViewer.id, viewer.id);
    expect(ids(await discover(viewer.token))).toEqual([ok.id]);

    // ...and the blockers don't see the viewer either
    expect(ids(await discover(blockedByViewer.token))).not.toContain(viewer.id);
    expect(ids(await discover(blockedViewer.token))).not.toContain(viewer.id);
  });

  it('excludes people the viewer already liked, passed or hid, and people who hid the viewer', async () => {
    const viewer = await makeUser();
    const [liked, passed, hidden, hidViewer, passedViewer] = await Promise.all(
      Array.from({ length: 5 }, () => makeUser()),
    );
    const api = authed(viewer.token);
    await api.post('/interactions').send({ toUserId: liked.id, type: 'LIKE' });
    await api.post('/interactions').send({ toUserId: passed.id, type: 'PASS' });
    await api.post('/interactions').send({ toUserId: hidden.id, type: 'HIDE' });
    await authed(hidViewer.token).post('/interactions').send({ toUserId: viewer.id, type: 'HIDE' });
    await authed(passedViewer.token)
      .post('/interactions')
      .send({ toUserId: viewer.id, type: 'PASS' });

    // Someone who passed on the viewer can still be shown (they might not have seen the best of them).
    expect(ids(await discover(viewer.token))).toEqual([passedViewer.id]);
  });

  it('applies the intention filter in both directions', async () => {
    const viewer = await makeUser({ intention: 'FRIENDS' }); // default filter = own intention
    await makeUser({ intention: 'DATING' });
    const friendsOnly = await makeUser({ intention: 'FRIENDS' });
    await makeUser({ intention: 'FRIENDS', prefs: { intentionFilter: 'DATING' } }); // only wants dating profiles
    const open = await makeUser({ intention: 'FRIENDS', prefs: { intentionFilter: 'ANY' } });
    expect(ids(await discover(viewer.token)).sort()).toEqual([friendsOnly.id, open.id].sort());
  });

  it('shows both intentions with an ANY filter, and explains the difference', async () => {
    const viewer = await makeUser({ intention: 'FRIENDS', prefs: { intentionFilter: 'ANY' } });
    const dater = await makeUser({ intention: 'DATING', prefs: { intentionFilter: 'ANY' } });
    const body = await discover(viewer.token);
    expect(ids(body)).toEqual([dater.id]);
    expect(body.data[0].whyShown).toMatch(
      /^They chose Dating, and you are open to Friends and Dating\./,
    );
  });

  it("applies age ranges in both directions (either side's range excludes)", async () => {
    const viewer = await makeUser({ age: 30, prefs: { ageMin: 25, ageMax: 35 } });
    const inRange = await makeUser({ age: 28 });
    await makeUser({ age: 24 }); // too young for the viewer
    await makeUser({ age: 36 }); // too old for the viewer
    await makeUser({ age: 27, prefs: { ageMin: 18, ageMax: 29 } }); // viewer too old for them
    expect(ids(await discover(viewer.token))).toEqual([inRange.id]);
  });

  it('applies "show me" gender lists in both directions', async () => {
    const viewer = await makeUser({
      gender: 'MAN',
      prefs: { showGender: ['WOMAN', 'NON_BINARY'] },
    });
    const woman = await makeUser({ gender: 'WOMAN' });
    const nonBinary = await makeUser({ gender: 'NON_BINARY' });
    await makeUser({ gender: 'MAN' });
    await makeUser({ gender: 'PREFER_NOT_TO_SAY' }); // only shown to "everyone"
    await makeUser({ gender: 'WOMAN', prefs: { showGender: ['WOMAN'] } }); // doesn't want to see men
    expect(ids(await discover(viewer.token)).sort()).toEqual([woman.id, nonBinary.id].sort());
  });

  it('applies max distance in both directions', async () => {
    const viewer = await makeUser({ area: 'Jawalakhel', prefs: { maxDistanceKm: 10 } });
    const near = await makeUser({ area: 'Pulchowk' });
    await makeUser({ area: 'Taumadhi' }); // 11.4 km: outside the viewer's 10 km
    await makeUser({ area: 'Boudha', prefs: { maxDistanceKm: 5 } }); // 7.2 km: outside their 5 km
    expect(ids(await discover(viewer.token))).toEqual([near.id]);
  });

  it('excludes connected and unmatched people', async () => {
    const viewer = await makeUser();
    const other = await makeUser();
    await authed(viewer.token).post('/interactions').send({ toUserId: other.id, type: 'LIKE' });
    await authed(other.token).post('/interactions').send({ toUserId: viewer.id, type: 'LIKE' });
    expect(ids(await discover(viewer.token))).toEqual([]);
    expect(ids(await discover(other.token))).toEqual([]);
  });
});

describe('GET /discovery: order and pagination', () => {
  it('orders by shared interests, then most recently active', async () => {
    const viewer = await makeUser({ interests: ['Hiking', 'Music', 'Coffee', 'Reading', 'Dance'] });
    const oneShared = await makeUser({
      interests: ['Hiking', 'Cycling', 'Camping'],
      minutesSinceActive: 0,
    });
    const threeShared = await makeUser({
      interests: ['Hiking', 'Music', 'Coffee'],
      minutesSinceActive: 300,
    });
    const twoSharedOld = await makeUser({
      interests: ['Hiking', 'Music', 'Cycling'],
      minutesSinceActive: 120,
    });
    const twoSharedRecent = await makeUser({
      interests: ['Coffee', 'Reading', 'Cycling'],
      minutesSinceActive: 5,
    });
    const noneShared = await makeUser({ interests: ['Cycling', 'Camping', 'Running'] });
    expect(ids(await discover(viewer.token))).toEqual([
      threeShared.id,
      twoSharedRecent.id,
      twoSharedOld.id,
      oneShared.id,
      noneShared.id,
    ]);
  });

  it('pages with a cursor without gaps or duplicates', async () => {
    const viewer = await makeUser();
    const created = [];
    for (let i = 0; i < 7; i += 1) created.push((await makeUser({ minutesSinceActive: i % 3 })).id);

    const seen = [];
    let cursor = null;
    let pages = 0;
    do {
      const body = await discover(viewer.token, `?limit=3${cursor ? `&cursor=${cursor}` : ''}`);
      seen.push(...ids(body));
      cursor = body.meta.nextCursor;
      pages += 1;
    } while (cursor);
    expect(pages).toBe(3);
    expect(seen.sort()).toEqual(created.sort());
  });

  it('keeps paging correctly after the viewer interacts with cards from page 1', async () => {
    const viewer = await makeUser();
    for (let i = 0; i < 5; i += 1) await makeUser({ minutesSinceActive: i });
    const first = await discover(viewer.token, '?limit=2');
    for (const card of first.data) {
      await authed(viewer.token)
        .post('/interactions')
        .send({ toUserId: card.userId, type: 'PASS' });
    }
    const second = await discover(viewer.token, `?limit=2&cursor=${first.meta.nextCursor}`);
    expect(second.data).toHaveLength(2);
    expect(ids(second)).not.toEqual(expect.arrayContaining(ids(first)));
  });
});

describe('whyShown', () => {
  const base = { viewer: { intention: 'FRIENDS', city: 'Lalitpur' }, filter: 'FRIENDS' };

  it('uses only real shared facts', () => {
    expect(
      buildWhyShown({
        ...base,
        candidate: { intention: 'FRIENDS', city: 'Kathmandu' },
        shared: [],
      }),
    ).toBe('You both chose Friends.');
    expect(
      buildWhyShown({
        ...base,
        candidate: { intention: 'FRIENDS', city: 'Lalitpur' },
        shared: ['Hiking'],
      }),
    ).toBe('You both chose Friends. You share Hiking. You are both in Lalitpur.');
  });

  it('names at most 3 interests', () => {
    expect(
      buildWhyShown({
        ...base,
        candidate: { intention: 'FRIENDS', city: 'Pokhara' },
        shared: ['Coffee', 'Dance', 'Hiking', 'Music', 'Reading'],
      }),
    ).toBe('You both chose Friends. You share Coffee, Dance, Hiking and 2 more.');
  });

  it('explains a different intention that the filter allows', () => {
    expect(
      buildWhyShown({
        viewer: { intention: 'FRIENDS', city: 'Lalitpur' },
        filter: 'DATING',
        candidate: { intention: 'DATING', city: 'Pokhara' },
        shared: [],
      }),
    ).toBe('They chose Dating, which matches your discovery filter.');
  });
});

describe('cursor encoding', () => {
  it('round-trips through the API', async () => {
    const viewer = await makeUser();
    const a = await makeUser({ minutesSinceActive: 1 });
    const b = await makeUser({ minutesSinceActive: 2 });
    const [rows] = await pool.query(
      'SELECT COALESCE(last_active_at, created_at) AS activity FROM users WHERE id = ?',
      [a.id],
    );
    const cursor = encodeCursor({ shared_count: 3, activity: rows[0].activity, user_id: a.id });
    expect(ids(await discover(viewer.token, `?cursor=${cursor}`))).toEqual([b.id]);
  });
});
