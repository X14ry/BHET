'use strict';

const { closePool } = require('../src/config/db');
const { authed } = require('./helpers/auth');
const { makeUser, resetUsers } = require('./helpers/fixtures');

beforeEach(async () => {
  await resetUsers();
});
afterAll(async () => {
  await closePool();
});

const add = (user, body) => authed(user.token).post('/me/trusted-contacts').send(body);

describe('/me/trusted-contacts', () => {
  it('saves contacts with a normalised phone and/or email and lists them', async () => {
    const user = await makeUser();
    const first = await add(user, { name: '  Didi ', phone: '+977 981-234 5678' });
    expect(first.status).toBe(201);
    expect(first.body.data).toEqual({
      id: expect.any(Number),
      name: 'Didi',
      phone: '+9779812345678',
      email: null,
      createdAt: expect.any(String),
    });
    await add(user, { name: 'Roommate', email: ' Room.Mate@Example.TEST ' });

    const list = await authed(user.token).get('/me/trusted-contacts');
    expect(list.body.data.map((c) => [c.name, c.phone, c.email])).toEqual([
      ['Didi', '+9779812345678', null],
      ['Roommate', null, 'room.mate@example.test'],
    ]);
  });

  it('allows at most 3, even when added in parallel', async () => {
    const user = await makeUser();
    const results = await Promise.all(
      Array.from({ length: 5 }, (_, i) =>
        add(user, { name: `Friend ${i}`, phone: `98100000${i}0` }),
      ),
    );
    expect(results.map((r) => r.status).sort()).toEqual([201, 201, 201, 409, 409]);
    expect(results.find((r) => r.status === 409).body.error.code).toBe('TRUSTED_CONTACT_LIMIT');
    expect((await authed(user.token).get('/me/trusted-contacts')).body.data).toHaveLength(3);
  });

  it.each([
    ['no phone or email', { name: 'Nobody' }],
    ['a bad phone', { name: 'X', phone: '12ab' }],
    ['a bad email', { name: 'X', email: 'not-an-email' }],
    ['no name', { phone: '9812345678' }],
    ['a name over 80 characters', { name: 'n'.repeat(81), phone: '9812345678' }],
  ])('rejects %s', async (_label, body) => {
    const user = await makeUser();
    const res = await add(user, body);
    expect(res.status).toBe(422);
  });

  it("deletes only the caller's own contacts (IDOR)", async () => {
    const owner = await makeUser();
    const other = await makeUser();
    const contact = (await add(owner, { name: 'Didi', phone: '9812345678' })).body.data;

    const denied = await authed(other.token).delete(`/me/trusted-contacts/${contact.id}`);
    expect(denied.status).toBe(404);
    expect((await authed(owner.token).get('/me/trusted-contacts')).body.data).toHaveLength(1);

    expect((await authed(owner.token).delete(`/me/trusted-contacts/${contact.id}`)).status).toBe(
      204,
    );
    expect((await authed(owner.token).get('/me/trusted-contacts')).body.data).toEqual([]);
  });
});
