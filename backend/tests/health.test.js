'use strict';

const request = require('supertest');
const app = require('../src/app');
const { pool, closePool } = require('../src/config/db');

afterAll(async () => {
  await closePool();
});

describe('GET /health', () => {
  it('reports API and database as up (versioned path)', async () => {
    const res = await request(app).get('/api/v1/health');
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ data: { status: 'ok', db: 'up' } });
  });

  it('is also available at the root path for load balancers', async () => {
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body.data.db).toBe('up');
  });

  it('sets security headers and hides the framework', async () => {
    const res = await request(app).get('/api/v1/health');
    expect(res.headers['x-content-type-options']).toBe('nosniff');
    expect(res.headers['x-powered-by']).toBeUndefined();
  });
});

describe('error envelope', () => {
  it('returns NOT_FOUND for unknown routes', async () => {
    const res = await request(app).get('/api/v1/does-not-exist');
    expect(res.status).toBe(404);
    expect(res.body.error.code).toBe('NOT_FOUND');
    expect(typeof res.body.error.message).toBe('string');
  });

  it('returns INVALID_JSON for malformed bodies', async () => {
    const res = await request(app)
      .post('/api/v1/health')
      .set('Content-Type', 'application/json')
      .send('{"broken":');
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('INVALID_JSON');
  });
});

describe('schema and catalog seed', () => {
  it('creates every table from section 5', async () => {
    const [rows] = await pool.query(
      'SELECT table_name AS name FROM information_schema.tables WHERE table_schema = DATABASE()',
    );
    const tables = rows.map((row) => row.name);
    const expected = [
      'users',
      'profiles',
      'areas',
      'interests',
      'user_interests',
      'photos',
      'discovery_preferences',
      'interactions',
      'connections',
      'messages',
      'venues',
      'meetup_plans',
      'trusted_contacts',
      'blocks',
      'reports',
      'report_reasons',
      'refresh_tokens',
      'otp_codes',
      'device_tokens',
      'icebreakers',
      'audit_log',
      'schema_migrations',
    ];
    expect(tables).toEqual(expect.arrayContaining(expected));
  });

  it('seeds the catalogs with the required counts', async () => {
    const count = async (table) => {
      const [rows] = await pool.query(`SELECT COUNT(*) AS n FROM ${table}`);
      return rows[0].n;
    };
    expect(await count('interests')).toBe(30);
    expect(await count('venues')).toBe(25);
    expect(await count('icebreakers')).toBe(20);
    expect(await count('report_reasons')).toBe(7);
    expect(await count('areas')).toBeGreaterThanOrEqual(20);
  });

  it('rejects discovery preferences with an invalid age range', async () => {
    const [result] = await pool.query(
      "INSERT INTO users (email, password_hash, date_of_birth) VALUES ('check@example.test', 'x', '2000-01-01')",
    );
    await expect(
      pool.query(
        'INSERT INTO discovery_preferences (user_id, age_min, age_max) VALUES (?, 30, 20)',
        [result.insertId],
      ),
    ).rejects.toMatchObject({ code: 'ER_CHECK_CONSTRAINT_VIOLATED' });
    await pool.query('DELETE FROM users WHERE id = ?', [result.insertId]);
  });
});
