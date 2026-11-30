'use strict';

const { pool, closePool } = require('../src/config/db');
const { env } = require('../src/config/env');
const seedDemoUsers = require('../db/seeds/002_demo_users');
const { DEMO_PASSWORD, DEMO_EMAIL_DOMAIN, DEMO_COUNT } = seedDemoUsers;
const { authed, post } = require('./helpers/auth');
const { makeUser, resetUsers } = require('./helpers/fixtures');

const quiet = () => {};

async function runSeed(seedEnv = env) {
  const connection = await pool.getConnection();
  try {
    await connection.beginTransaction();
    await seedDemoUsers({ connection, env: seedEnv, log: quiet });
    await connection.commit();
  } finally {
    connection.release();
  }
}

const demoRows = async () => {
  const [rows] = await pool.query(
    `SELECT u.id, u.email, u.email_verified, u.status,
            TIMESTAMPDIFF(YEAR, u.date_of_birth, UTC_DATE()) AS age,
            p.profile_complete, p.bio, a.city,
            (SELECT COUNT(*) FROM user_interests ui WHERE ui.user_id = u.id) AS interest_count
     FROM users u JOIN profiles p ON p.user_id = u.id JOIN areas a ON a.id = p.area_id
     WHERE u.email LIKE ?`,
    [`%@${DEMO_EMAIL_DOMAIN}`],
  );
  return rows;
};

beforeAll(async () => {
  await resetUsers();
});

afterAll(async () => {
  await resetUsers();
  await closePool();
});

describe('002_demo_users seed', () => {
  it('creates 40 complete, clearly fictional adults across the four cities, idempotently', async () => {
    await runSeed();
    await runSeed(); // second run must not duplicate anything
    const rows = await demoRows();

    expect(rows).toHaveLength(DEMO_COUNT);
    for (const row of rows) {
      expect(row).toMatchObject({ email_verified: 1, status: 'ACTIVE', profile_complete: 1 });
      expect(row.age).toBeGreaterThanOrEqual(19);
      expect(row.interest_count).toBeGreaterThanOrEqual(3);
      expect(row.interest_count).toBeLessThanOrEqual(10);
      expect(row.bio).toMatch(/\(Demo profile\)$/);
    }
    expect(new Set(rows.map((r) => r.city))).toEqual(
      new Set(['Kathmandu', 'Lalitpur', 'Bhaktapur', 'Pokhara']),
    );
  });

  it('lets demo users log in with the documented password', async () => {
    const res = await post('/auth/login', {
      email: `demo01@${DEMO_EMAIL_DOMAIN}`,
      password: DEMO_PASSWORD,
    });
    expect(res.status).toBe(200);
    expect(res.body.data.profileComplete).toBe(true);
  });

  it('fills discovery for a new user straight away', async () => {
    // Demo users keep default preferences (their own intention), so a Friends viewer sees the
    // 20 Friends demo users: 2 pages of 10.
    const viewer = await makeUser({ intention: 'FRIENDS', prefs: { intentionFilter: 'ANY' } });
    const res = await authed(viewer.token).get('/discovery?limit=10');
    expect(res.status).toBe(200);
    expect(res.body.data).toHaveLength(10);
    expect(res.body.meta.nextCursor).not.toBeNull();
    const next = await authed(viewer.token).get(
      `/discovery?limit=10&cursor=${res.body.meta.nextCursor}`,
    );
    expect(next.body.data).toHaveLength(10);
    expect(next.body.meta.nextCursor).toBeNull();
    for (const card of res.body.data) {
      expect(card.whyShown).toMatch(/^(You both chose|They chose)/);
    }
  });

  it('never runs in production', async () => {
    await resetUsers();
    await runSeed({ ...env, NODE_ENV: 'production' });
    expect(await demoRows()).toHaveLength(0);
  });
});
