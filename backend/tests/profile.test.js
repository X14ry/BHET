'use strict';

const { pool, closePool } = require('../src/config/db');
const { captureOtpCodes, createSession, authed, post, PASSWORD } = require('./helpers/auth');

let interestIds;
let areaId;

beforeAll(async () => {
  captureOtpCodes();
  const [interests] = await pool.query('SELECT id FROM interests ORDER BY id LIMIT 12');
  interestIds = interests.map((row) => row.id);
  const [areas] = await pool.query("SELECT id FROM areas WHERE name = 'Jawalakhel'");
  areaId = areas[0].id;
});

afterAll(async () => {
  jest.restoreAllMocks();
  await closePool();
});

async function completeProfile(api) {
  await api.put('/me/profile').send({
    displayName: 'Asha',
    gender: 'WOMAN',
    intention: 'FRIENDS',
    areaId,
  });
  return api.put('/me/interests').send({ interestIds: interestIds.slice(0, 3) });
}

describe('GET /me', () => {
  it('requires authentication', async () => {
    const res = await authed('not-a-token').get('/me');
    expect(res.status).toBe(401);
    expect(res.body.error.code).toBe('INVALID_TOKEN');
  });

  it('returns an empty profile and what is missing for a new account', async () => {
    const { accessToken, email, userId } = await createSession();
    const res = await authed(accessToken).get('/me');
    expect(res.status).toBe(200);
    expect(res.body.data).toEqual({
      account: expect.objectContaining({ id: userId, email, emailVerified: true }),
      profile: {
        displayName: null,
        gender: null,
        bio: null,
        intention: null,
        area: null,
        showArea: true,
      },
      interests: [],
      photos: [],
      profileComplete: false,
      missing: ['displayName', 'gender', 'intention', 'interests', 'area'],
    });
    expect(JSON.stringify(res.body)).not.toMatch(/password|hash|latitude|longitude/i);
  });
});

describe('PUT /me/profile', () => {
  it('saves a partial update and leaves other fields unchanged', async () => {
    const api = authed((await createSession()).accessToken);
    const first = await api
      .put('/me/profile')
      .send({ displayName: '  Asha   Gurung ', gender: 'WOMAN' });
    expect(first.status).toBe(200);
    expect(first.body.data.profile).toMatchObject({ displayName: 'Asha Gurung', gender: 'WOMAN' });

    const second = await api
      .put('/me/profile')
      .send({ intention: 'DATING', areaId, showArea: false });
    expect(second.body.data.profile).toEqual({
      displayName: 'Asha Gurung',
      gender: 'WOMAN',
      bio: null,
      intention: 'DATING',
      area: { id: areaId, name: 'Jawalakhel', city: 'Lalitpur' },
      showArea: false,
    });
    expect(second.body.data.missing).toEqual(['interests']);
  });

  it('cleans the bio: control characters removed, blank lines collapsed, empty clears it', async () => {
    const api = authed((await createSession()).accessToken);
    const res = await api
      .put('/me/profile')
      .send({ bio: '  Hi!\u0007\r\n\r\n\r\n\r\nI like momo.\u0000  ' });
    expect(res.body.data.profile.bio).toBe('Hi!\n\nI like momo.');

    const cleared = await api.put('/me/profile').send({ bio: '   ' });
    expect(cleared.body.data.profile.bio).toBeNull();
    const nulled = await api.put('/me/profile').send({ bio: null });
    expect(nulled.status).toBe(200);
  });

  it.each([
    ['too short name', { displayName: 'A' }, 'displayName'],
    ['name with symbols', { displayName: 'Asha <script>' }, 'displayName'],
    ['name over 50', { displayName: 'a'.repeat(51) }, 'displayName'],
    ['bio over 300', { bio: 'x'.repeat(301) }, 'bio'],
    ['unknown gender', { gender: 'ROBOT' }, 'gender'],
    ['bad intention', { intention: 'MARRIAGE' }, 'intention'],
    ['string areaId', { areaId: '5' }, 'areaId'],
    ['showArea not boolean', { showArea: 'yes' }, 'showArea'],
  ])('returns 422 for %s', async (_label, body, field) => {
    const api = authed((await createSession()).accessToken);
    const res = await api.put('/me/profile').send(body);
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
    expect(res.body.error.details.map((d) => d.path)).toContain(field);
  });

  it('refuses to change the date of birth through the profile (strict body)', async () => {
    const api = authed((await createSession()).accessToken);
    const res = await api
      .put('/me/profile')
      .send({ displayName: 'Asha', dateOfBirth: '1990-01-01' });
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });

  it('rejects an empty body and an unknown area', async () => {
    const api = authed((await createSession()).accessToken);
    const empty = await api.put('/me/profile').send({});
    expect(empty.status).toBe(422);
    const unknownArea = await api.put('/me/profile').send({ areaId: 999999 });
    expect(unknownArea.status).toBe(422);
    expect(unknownArea.body.error.code).toBe('UNKNOWN_AREA');
  });
});

describe('PUT /me/interests', () => {
  it('replaces the whole set', async () => {
    const api = authed((await createSession()).accessToken);
    await api.put('/me/interests').send({ interestIds: interestIds.slice(0, 5) });
    const res = await api.put('/me/interests').send({ interestIds: interestIds.slice(5, 8) });
    expect(res.status).toBe(200);
    expect(res.body.data.interests.map((i) => i.id).sort()).toEqual(interestIds.slice(5, 8).sort());
  });

  it.each([
    ['fewer than 3', () => interestIds.slice(0, 2)],
    ['more than 10', () => interestIds.slice(0, 11)],
    ['duplicates', () => [interestIds[0], interestIds[0], interestIds[1]]],
    ['non-integer ids', () => ['a', 'b', 'c']],
  ])('returns 422 VALIDATION_ERROR for %s', async (_label, ids) => {
    const api = authed((await createSession()).accessToken);
    const res = await api.put('/me/interests').send({ interestIds: ids() });
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });

  it('rejects ids that are not in the catalog', async () => {
    const api = authed((await createSession()).accessToken);
    const res = await api
      .put('/me/interests')
      .send({ interestIds: [interestIds[0], interestIds[1], 999999] });
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('UNKNOWN_INTEREST');
    expect(res.body.error.details[0].message).toContain('999999');
  });
});

describe('profile completeness', () => {
  it('becomes complete with name, gender, intention, area and 3 interests (photos and bio optional)', async () => {
    const session = await createSession();
    const api = authed(session.accessToken);
    const res = await completeProfile(api);
    expect(res.body.data.profileComplete).toBe(true);
    expect(res.body.data.missing).toEqual([]);

    const [rows] = await pool.query('SELECT profile_complete FROM profiles WHERE user_id = ?', [
      session.userId,
    ]);
    expect(rows[0].profile_complete).toBe(1);

    const login = await post('/auth/login', { email: session.email, password: PASSWORD });
    expect(login.body.data.profileComplete).toBe(true);
  });

  it('is stored for interests-first setup too (profile row created on demand)', async () => {
    const session = await createSession();
    const api = authed(session.accessToken);
    const res = await api.put('/me/interests').send({ interestIds: interestIds.slice(0, 3) });
    expect(res.status).toBe(200);
    expect(res.body.data.missing).toEqual(['displayName', 'gender', 'intention', 'area']);
  });
});
