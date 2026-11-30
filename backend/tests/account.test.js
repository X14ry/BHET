'use strict';

const fs = require('fs');
const path = require('path');
const { env } = require('../src/config/env');
const { pool, closePool } = require('../src/config/db');
const { captureOtpCodes, createSession, authed, post, PASSWORD } = require('./helpers/auth');
const { makeUser, resetUsers, venueId, hoursFromNow } = require('./helpers/fixtures');
const { startRealtimeServer, nextEvent } = require('./helpers/socket');
const images = require('./helpers/images');

let rt;
beforeAll(async () => {
  captureOtpCodes();
  rt = await startRealtimeServer();
});
beforeEach(async () => {
  await resetUsers();
});
afterEach(() => rt.disconnectAll());
afterAll(async () => {
  jest.restoreAllMocks();
  await rt.close();
  await closePool();
  fs.rmSync(env.UPLOAD_DIR_ABS, { recursive: true, force: true });
});

/** A real account (password login works) with a full profile, connected to `partner`. */
async function richAccount() {
  const session = await createSession();
  const api = authed(session.accessToken);
  const [areas] = await pool.query("SELECT id FROM areas WHERE name = 'Jawalakhel'");
  const [interests] = await pool.query('SELECT id FROM interests ORDER BY id LIMIT 3');
  await api
    .put('/me/profile')
    .send({ displayName: 'Asha', gender: 'WOMAN', intention: 'FRIENDS', areaId: areas[0].id });
  await api.put('/me/interests').send({ interestIds: interests.map((i) => i.id) });
  const photo = await api
    .post('/me/photos')
    .attach('photo', await images.jpeg(), { filename: 'a.jpg', contentType: 'image/jpeg' });
  await api.post('/me/trusted-contacts').send({ name: 'Didi', phone: '9812345678' });
  await api
    .post('/me/device-token')
    .send({ fcmToken: 'device-token-secret-abc', platform: 'ANDROID' });

  const partner = await makeUser({ displayName: 'Bibek' });
  await api.post('/interactions').send({ toUserId: partner.id, type: 'LIKE' });
  const match = await authed(partner.token)
    .post('/interactions')
    .send({ toUserId: session.userId, type: 'LIKE' });
  const connectionId = match.body.data.connection.id;
  await api.post(`/connections/${connectionId}/messages`).send({ body: 'Hi Bibek' });
  await authed(partner.token)
    .post(`/connections/${connectionId}/messages`)
    .send({ body: 'Hi Asha' });
  await api
    .post(`/connections/${connectionId}/meetups`)
    .send({ venueId: await venueId(), scheduledAt: hoursFromNow(24) });

  const spammer = await makeUser({ displayName: 'Spammer' });
  await api.post('/safety/report').send({ userId: spammer.id, reason: 'SCAM_SPAM' });
  await api.post('/safety/block').send({ userId: spammer.id });
  // someone reported Asha: must NOT appear in Asha's export
  await authed(partner.token)
    .post('/safety/report')
    .send({ userId: session.userId, reason: 'OTHER', details: 'secret reporter text' });

  return { ...session, api, partner, spammer, connectionId, photoUrl: photo.body.data.url };
}

describe('GET /me/export', () => {
  it('returns all of my data as a JSON download, without secrets or reports about me', async () => {
    const me = await richAccount();
    const res = await me.api.get('/me/export');
    expect(res.status).toBe(200);
    expect(res.headers['content-disposition']).toBe(
      `attachment; filename="bhet-export-${me.userId}.json"`,
    );
    const d = res.body.data;

    expect(d.format).toBe('bhet-export-v1');
    expect(d.account).toMatchObject({ id: me.userId, email: me.email });
    expect(d.profile).toMatchObject({
      displayName: 'Asha',
      intention: 'FRIENDS',
      area: { name: 'Jawalakhel', city: 'Lalitpur' },
    });
    expect(d.interests).toHaveLength(3);
    expect(d.photos).toHaveLength(1);
    expect(d.trustedContacts).toEqual([
      expect.objectContaining({ name: 'Didi', phone: '9812345678' }),
    ]);
    expect(d.devices).toEqual([expect.objectContaining({ platform: 'ANDROID' })]);
    expect(d.interactions).toEqual([
      expect.objectContaining({ toUserId: me.partner.id, type: 'LIKE' }),
    ]);
    expect(d.connections).toEqual([
      expect.objectContaining({ otherDisplayName: 'Bibek', status: 'ACTIVE' }),
    ]);
    expect(d.messages.map((m) => [m.body, m.fromMe])).toEqual([
      ['Hi Bibek', true],
      ['Hi Asha', false],
    ]);
    expect(d.meetups).toEqual([
      expect.objectContaining({ proposedByMe: true, status: 'PROPOSED' }),
    ]);
    expect(d.blockedUsers).toEqual([expect.objectContaining({ userId: me.spammer.id })]);
    expect(d.reportsFiled).toEqual([
      expect.objectContaining({ reportedUserId: me.spammer.id, reason: 'SCAM_SPAM' }),
    ]);
    expect(d.safetyActions.map((a) => a.action).sort()).toEqual(['BLOCK', 'REPORT']);

    const text = JSON.stringify(res.body);
    expect(text).not.toMatch(/password|hash|device-token-secret|secret reporter text|refresh/i);
  });
});

describe('DELETE /me', () => {
  it('needs the correct password, and limits wrong attempts', async () => {
    const me = await createSession();
    const wrong = await authed(me.accessToken).delete('/me').send({ password: 'Wrong12345' });
    expect(wrong.status).toBe(400);
    expect(wrong.body.error.code).toBe('WRONG_PASSWORD');
    expect((await authed(me.accessToken).delete('/me').send({})).status).toBe(422);

    for (let i = 0; i < 4; i += 1)
      await authed(me.accessToken).delete('/me').send({ password: 'Wrong12345' });
    const limited = await authed(me.accessToken).delete('/me').send({ password: PASSWORD });
    expect(limited.status).toBe(429);
    const [[row]] = await pool.query('SELECT COUNT(*) AS n FROM users WHERE id = ?', [me.userId]);
    expect(row.n).toBe(1);
  });

  it('hard-deletes everything personal, keeps anonymised reports, and tells chat partners', async () => {
    const me = await richAccount();
    const filePath = path.join(env.UPLOAD_DIR_ABS, path.basename(new URL(me.photoUrl).pathname));
    expect(fs.existsSync(filePath)).toBe(true);
    const partnerSocket = await rt.connect(me.partner.token);
    const mySocket = await rt.connect(me.accessToken);
    const removed = nextEvent(partnerSocket, 'connection:removed');
    const dropped = nextEvent(mySocket, 'disconnect');

    const res = await me.api.delete('/me').send({ password: PASSWORD });
    expect(res.status).toBe(204);

    expect(await removed).toEqual({ connectionId: me.connectionId, reason: 'UNMATCHED' });
    await dropped;
    expect(fs.existsSync(filePath)).toBe(false);

    const count = async (sql, params) => (await pool.query(sql, params))[0][0].n;
    const id = me.userId;
    const leftovers = {
      users: await count('SELECT COUNT(*) AS n FROM users WHERE id = ?', [id]),
      profiles: await count('SELECT COUNT(*) AS n FROM profiles WHERE user_id = ?', [id]),
      photos: await count('SELECT COUNT(*) AS n FROM photos WHERE user_id = ?', [id]),
      interests: await count('SELECT COUNT(*) AS n FROM user_interests WHERE user_id = ?', [id]),
      interactions: await count(
        'SELECT COUNT(*) AS n FROM interactions WHERE from_user_id = ? OR to_user_id = ?',
        [id, id],
      ),
      connections: await count(
        'SELECT COUNT(*) AS n FROM connections WHERE user_a_id = ? OR user_b_id = ?',
        [id, id],
      ),
      messages: await count('SELECT COUNT(*) AS n FROM messages WHERE connection_id = ?', [
        me.connectionId,
      ]),
      meetups: await count('SELECT COUNT(*) AS n FROM meetup_plans WHERE connection_id = ?', [
        me.connectionId,
      ]),
      trustedContacts: await count('SELECT COUNT(*) AS n FROM trusted_contacts WHERE user_id = ?', [
        id,
      ]),
      blocks: await count(
        'SELECT COUNT(*) AS n FROM blocks WHERE blocker_id = ? OR blocked_id = ?',
        [id, id],
      ),
      refreshTokens: await count('SELECT COUNT(*) AS n FROM refresh_tokens WHERE user_id = ?', [
        id,
      ]),
      otpCodes: await count('SELECT COUNT(*) AS n FROM otp_codes WHERE user_id = ?', [id]),
      deviceTokens: await count('SELECT COUNT(*) AS n FROM device_tokens WHERE user_id = ?', [id]),
    };
    expect(Object.values(leftovers).every((n) => n === 0)).toBe(true);

    // Moderation history survives, anonymised
    const [reports] = await pool.query('SELECT reporter_id, reported_id FROM reports ORDER BY id');
    expect(reports).toEqual([
      { reporter_id: null, reported_id: me.spammer.id }, // Asha's report about the spammer
      { reporter_id: me.partner.id, reported_id: null }, // the partner's report about Asha
    ]);
    const [audit] = await pool.query(
      "SELECT actor_id, entity_id FROM audit_log WHERE action = 'DELETE_ACCOUNT'",
    );
    expect(audit).toEqual([{ actor_id: null, entity_id: id }]);

    // Gone for the partner (whose own account is untouched), the token is dead, the email is free again
    expect((await authed(me.partner.token).get('/connections')).body.data).toEqual([]);
    expect((await authed(me.partner.token).get('/me')).status).toBe(200);
    expect((await me.api.get('/me')).status).toBe(401);
    const again = await post('/auth/register', {
      email: me.email,
      password: PASSWORD,
      dateOfBirth: '1999-04-01',
    });
    expect(again.status).toBe(201);
  });
});
