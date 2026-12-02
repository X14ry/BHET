'use strict';

const { pool, closePool } = require('../src/config/db');
const { authed } = require('./helpers/auth');
const { makeUser, makeAdmin, resetUsers } = require('./helpers/fixtures');

beforeEach(async () => {
  await resetUsers();
});
afterAll(async () => {
  await closePool();
});

const get = (user) => authed(user.token).get('/me/verification');
const step = (user, name) => authed(user.token).post(`/me/verification/steps/${name}`);
const submit = (user) => authed(user.token).post('/me/verification/submit');
const review = (admin, userId, status) =>
  authed(admin.token).patch(`/admin/users/${userId}/verification`).send({ status });

async function submitted() {
  const user = await makeUser();
  await step(user, 'selfie');
  await step(user, 'id-document');
  expect((await submit(user)).body.data.status).toBe('PENDING');
  return user;
}

describe('/me/verification (demo)', () => {
  it('starts as NOT_STARTED, labelled as a demo, without creating a row', async () => {
    const user = await makeUser();
    const res = await get(user);
    expect(res.status).toBe(200);
    expect(res.body.data).toEqual({
      status: 'NOT_STARTED',
      selfieDoneAt: null,
      idDocumentDoneAt: null,
      submittedAt: null,
      reviewedAt: null,
      demo: true,
    });
    const [rows] = await pool.query('SELECT * FROM identity_verifications');
    expect(rows).toHaveLength(0);
    expect((await authed('nope').get('/me/verification')).status).toBe(401);
  });

  it('records each step, then submit makes it PENDING (idempotent)', async () => {
    const user = await makeUser();
    const selfie = await step(user, 'selfie');
    expect(selfie.status).toBe(200);
    expect(selfie.body.data.selfieDoneAt).toEqual(expect.any(String));
    expect(selfie.body.data.idDocumentDoneAt).toBeNull();

    const early = await submit(user);
    expect(early.status).toBe(422);
    expect(early.body.error.code).toBe('VERIFICATION_INCOMPLETE');

    await step(user, 'id-document');
    const res = await submit(user);
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({ status: 'PENDING', submittedAt: expect.any(String) });
    expect((await submit(user)).body.data.status).toBe('PENDING');
  });

  it('rejects unknown steps and changes while pending', async () => {
    const user = await makeUser();
    const bad = await step(user, 'passport');
    expect(bad.status).toBe(422);
    expect(bad.body.error.code).toBe('VALIDATION_ERROR');

    const pending = await submitted();
    const res = await step(pending, 'selfie');
    expect(res.status).toBe(409);
    expect(res.body.error.code).toBe('VERIFICATION_PENDING');
  });
});

describe('PATCH /admin/users/:id/verification', () => {
  it('verifies a pending request, audited; verified users cannot change it', async () => {
    const admin = await makeAdmin();
    const user = await submitted();
    const res = await review(admin, user.id, 'VERIFIED');
    expect(res.status).toBe(200);
    expect(res.body.data).toMatchObject({
      userId: user.id,
      status: 'VERIFIED',
      reviewedAt: expect.any(String),
      demo: true,
    });
    expect((await get(user)).body.data.status).toBe('VERIFIED');
    const [audit] = await pool.query(
      "SELECT actor_id, entity_id FROM audit_log WHERE action = 'VERIFICATION_REVIEW'",
    );
    expect(audit).toEqual([{ actor_id: admin.id, entity_id: user.id }]);

    expect((await step(user, 'selfie')).body.error.code).toBe('ALREADY_VERIFIED');
    expect((await submit(user)).body.error.code).toBe('ALREADY_VERIFIED');
    expect((await review(admin, user.id, 'REJECTED')).body.error.code).toBe(
      'VERIFICATION_NOT_PENDING',
    );
  });

  it('a rejection clears the steps so the user can try again', async () => {
    const admin = await makeAdmin();
    const user = await submitted();
    await review(admin, user.id, 'REJECTED');
    const after = (await get(user)).body.data;
    expect(after).toMatchObject({ status: 'REJECTED', selfieDoneAt: null, idDocumentDoneAt: null });
    await step(user, 'selfie');
    await step(user, 'id-document');
    expect((await submit(user)).body.data.status).toBe('PENDING');
  });

  it('needs an admin, a pending request and someone else', async () => {
    const admin = await makeAdmin();
    const user = await makeUser();
    expect((await review(user, user.id, 'VERIFIED')).status).toBe(403);
    const notPending = await review(admin, user.id, 'VERIFIED');
    expect(notPending.status).toBe(409);
    expect(notPending.body.error.code).toBe('VERIFICATION_NOT_PENDING');
    expect((await review(admin, user.id, 'PENDING')).status).toBe(422);
    const self = await review(admin, admin.id, 'VERIFIED');
    expect(self.body.error.code).toBe('CANNOT_MODERATE_SELF');
  });

  it('is part of the data export and goes with the account', async () => {
    const user = await submitted();
    const exported = await authed(user.token).get('/me/export');
    expect(exported.body.data.identityVerification).toMatchObject({
      status: 'PENDING',
      demo: true,
    });
    await pool.query('DELETE FROM users WHERE id = ?', [user.id]);
    const [rows] = await pool.query('SELECT * FROM identity_verifications WHERE user_id = ?', [
      user.id,
    ]);
    expect(rows).toHaveLength(0);
  });
});
