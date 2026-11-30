'use strict';

const request = require('supertest');
const app = require('../src/app');
const { closePool } = require('../src/config/db');

afterAll(async () => {
  await closePool();
});

const get = (path) => request(app).get(`/api/v1/meta${path}`);

describe('GET /meta/* (public catalogs)', () => {
  it('lists the 30 interests with categories, cacheable', async () => {
    const res = await get('/interests');
    expect(res.status).toBe(200);
    expect(res.body.data).toHaveLength(30);
    expect(res.body.data[0]).toEqual({
      id: expect.any(Number),
      name: expect.any(String),
      category: expect.any(String),
    });
    expect(res.headers['cache-control']).toBe('public, max-age=3600');
  });

  it('lists areas without their centroid coordinates', async () => {
    const res = await get('/areas');
    expect(res.status).toBe(200);
    expect(res.body.data.length).toBeGreaterThanOrEqual(20);
    for (const area of res.body.data) {
      expect(Object.keys(area).sort()).toEqual(['city', 'id', 'name']);
    }
    const cities = new Set(res.body.data.map((a) => a.city));
    expect([...cities]).toEqual(
      expect.arrayContaining(['Kathmandu', 'Lalitpur', 'Bhaktapur', 'Pokhara']),
    );
  });

  it('lists report reasons in display order', async () => {
    const res = await get('/report-reasons');
    expect(res.status).toBe(200);
    expect(res.body.data.map((r) => r.code)).toEqual([
      'HARASSMENT',
      'UNSOLICITED_EXPLICIT',
      'FAKE_PROFILE',
      'LOCATION_PRESSURE',
      'UNDERAGE',
      'SCAM_SPAM',
      'OTHER',
    ]);
  });

  it('lists genders including "prefer not to say"', async () => {
    const res = await get('/genders');
    expect(res.status).toBe(200);
    expect(res.body.data.map((g) => g.code)).toContain('PREFER_NOT_TO_SAY');
  });

  it('returns 3 distinct random icebreakers by default, and honours count', async () => {
    const res = await get('/icebreakers/random');
    expect(res.status).toBe(200);
    expect(res.body.data).toHaveLength(3);
    expect(new Set(res.body.data.map((i) => i.id)).size).toBe(3);
    expect(res.headers['cache-control']).toBe('no-store');

    const five = await get('/icebreakers/random?count=5');
    expect(five.body.data).toHaveLength(5);
  });

  it.each(['0', '11', 'abc', '2.5'])('rejects count=%s', async (count) => {
    const res = await get(`/icebreakers/random?count=${count}`);
    expect(res.status).toBe(422);
    expect(res.body.error.details[0].path).toBe('count');
  });
});
