'use strict';

const fs = require('fs');
const path = require('path');
const request = require('supertest');
const sharp = require('sharp');
const app = require('../src/app');
const { env } = require('../src/config/env');
const { pool, closePool } = require('../src/config/db');
const { captureOtpCodes, createSession, authed } = require('./helpers/auth');
const images = require('./helpers/images');

beforeAll(() => {
  captureOtpCodes();
});

afterAll(async () => {
  jest.restoreAllMocks();
  await closePool();
  fs.rmSync(env.UPLOAD_DIR_ABS, { recursive: true, force: true });
});

function upload(
  accessToken,
  buffer,
  { filename = 'photo.jpg', contentType = 'image/jpeg', field = 'photo' } = {},
) {
  return authed(accessToken).post('/me/photos').attach(field, buffer, { filename, contentType });
}

/** Path on disk of a local-storage photo URL. */
const fileFor = (url) => path.join(env.UPLOAD_DIR_ABS, path.basename(new URL(url).pathname));

describe('POST /me/photos: accepted images', () => {
  it('re-encodes a large JPEG to max 1080 px and strips EXIF and GPS', async () => {
    const { accessToken, userId } = await createSession();
    const original = await images.jpegWithExif(2000, 1500);
    expect((await sharp(original).metadata()).exif).toBeDefined();

    const res = await upload(accessToken, original, { filename: '../../evil name.jpg' });
    expect(res.status).toBe(201);
    expect(res.body.data).toEqual({ id: expect.any(Number), url: expect.any(String), position: 1 });

    const { url } = res.body.data;
    expect(url).toMatch(new RegExp(`^${env.PUBLIC_BASE_URL}/uploads/[a-f0-9]{32}\\.jpg$`));
    const stored = fs.readFileSync(fileFor(url));
    const meta = await sharp(stored).metadata();
    expect(meta).toMatchObject({ format: 'jpeg', width: 1080, height: 810 });
    expect(meta.exif).toBeUndefined();
    expect(meta.xmp).toBeUndefined();
    expect(stored.includes(Buffer.from('Test Camera Owner'))).toBe(false);

    const [rows] = await pool.query('SELECT url, storage_key FROM photos WHERE user_id = ?', [
      userId,
    ]);
    expect(rows[0].url).toMatch(/^\/uploads\/[a-f0-9]{32}\.jpg$/); // relative: survives an IP change
  });

  it('accepts PNG (transparency flattened) and WebP, never enlarging small images', async () => {
    const { accessToken } = await createSession();
    const png = await upload(accessToken, await images.pngWithAlpha(600, 600), {
      filename: 'a.png',
      contentType: 'image/png',
    });
    expect(png.status).toBe(201);
    const pngMeta = await sharp(fs.readFileSync(fileFor(png.body.data.url))).metadata();
    expect(pngMeta).toMatchObject({ format: 'jpeg', width: 600, height: 600, hasAlpha: false });

    const webp = await upload(accessToken, await images.webp(500, 900), {
      filename: 'b.webp',
      contentType: 'image/webp',
    });
    expect(webp.status).toBe(201);
    expect(webp.body.data.position).toBe(2);
  });

  it('serves the stored photo as an image', async () => {
    const { accessToken } = await createSession();
    const res = await upload(accessToken, await images.jpeg());
    const { pathname } = new URL(res.body.data.url);
    const file = await request(app).get(pathname);
    expect(file.status).toBe(200);
    expect(file.headers['content-type']).toBe('image/jpeg');
    expect(file.headers['x-content-type-options']).toBe('nosniff');
  });
});

describe('POST /me/photos: rejected uploads', () => {
  let accessToken;
  beforeAll(async () => {
    ({ accessToken } = await createSession());
  });

  it('rejects a GIF (415)', async () => {
    const res = await upload(accessToken, await images.gif(), {
      filename: 'a.gif',
      contentType: 'image/gif',
    });
    expect(res.status).toBe(415);
    expect(res.body.error.code).toBe('UNSUPPORTED_MEDIA_TYPE');
  });

  it('rejects a text file disguised as a JPEG by name and Content-Type (magic bytes)', async () => {
    const res = await upload(accessToken, Buffer.from('<?php echo "hi"; ?>'.repeat(20)), {
      filename: 'shell.jpg',
      contentType: 'image/jpeg',
    });
    expect(res.status).toBe(415);
    expect(res.body.error.code).toBe('UNSUPPORTED_MEDIA_TYPE');
  });

  it('rejects a GIF that claims to be a PNG', async () => {
    const res = await upload(accessToken, await images.gif(), {
      filename: 'a.png',
      contentType: 'image/png',
    });
    expect(res.status).toBe(415);
  });

  it('rejects a damaged JPEG (422 INVALID_IMAGE)', async () => {
    const res = await upload(accessToken, images.corruptJpeg());
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('INVALID_IMAGE');
  });

  it('rejects a decompression bomb (30000 x 30000 px header)', async () => {
    const res = await upload(accessToken, images.hugeDimensionPng(), {
      filename: 'bomb.png',
      contentType: 'image/png',
    });
    expect(res.status).toBe(422);
    expect(res.body.error.code).toBe('INVALID_IMAGE');
  });

  it('rejects files over 5 MB (413)', async () => {
    const big = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), Buffer.alloc(5 * 1024 * 1024)]);
    const res = await upload(accessToken, big);
    expect(res.status).toBe(413);
    expect(res.body.error.code).toBe('FILE_TOO_LARGE');
  });

  it('rejects a wrong field name and a missing file', async () => {
    const wrongField = await upload(accessToken, await images.jpeg(), { field: 'image' });
    expect(wrongField.status).toBe(422);
    expect(wrongField.body.error.code).toBe('UNEXPECTED_FIELD');

    const noFile = await authed(accessToken).post('/me/photos').field('caption', 'hello');
    expect(noFile.status).toBe(422);
    expect(noFile.body.error.code).toBe('PHOTO_REQUIRED');

    const json = await authed(accessToken).post('/me/photos').send({ photo: 'base64...' });
    expect(json.status).toBe(422);
    expect(json.body.error.code).toBe('PHOTO_REQUIRED');
  });

  it('rejects unauthenticated uploads', async () => {
    const res = await request(app)
      .post('/api/v1/me/photos')
      .attach('photo', await images.jpeg(), { filename: 'a.jpg', contentType: 'image/jpeg' });
    expect(res.status).toBe(401);
  });

  it('stores nothing for rejected uploads', async () => {
    const { accessToken: token, userId } = await createSession();
    await upload(token, images.corruptJpeg());
    await upload(token, await images.gif(), { contentType: 'image/gif' });
    const [rows] = await pool.query('SELECT COUNT(*) AS n FROM photos WHERE user_id = ?', [userId]);
    expect(rows[0].n).toBe(0);
  });
});

describe('photo limit', () => {
  it('allows 4 photos, then 409 PHOTO_LIMIT_REACHED', async () => {
    const { accessToken } = await createSession();
    const jpeg = await images.jpeg(300, 300);
    for (let i = 1; i <= 4; i += 1) {
      const res = await upload(accessToken, jpeg);
      expect(res.body.data.position).toBe(i);
    }
    const fifth = await upload(accessToken, jpeg);
    expect(fifth.status).toBe(409);
    expect(fifth.body.error.code).toBe('PHOTO_LIMIT_REACHED');
  });

  it("never exceeds 4 under parallel uploads, and cleans up the losers' files", async () => {
    const { accessToken, userId } = await createSession();
    const jpeg = await images.jpeg(300, 300);
    const before = fs.existsSync(env.UPLOAD_DIR_ABS)
      ? fs.readdirSync(env.UPLOAD_DIR_ABS).length
      : 0;

    const results = await Promise.all(Array.from({ length: 7 }, () => upload(accessToken, jpeg)));
    const statuses = results.map((r) => r.status).sort();
    expect(statuses).toEqual([201, 201, 201, 201, 409, 409, 409]);

    const [rows] = await pool.query(
      'SELECT position FROM photos WHERE user_id = ? ORDER BY position',
      [userId],
    );
    expect(rows.map((r) => r.position)).toEqual([1, 2, 3, 4]);
    expect(fs.readdirSync(env.UPLOAD_DIR_ABS).length - before).toBe(4);
  });
});

describe('DELETE /me/photos/:id and PUT /me/photos/order', () => {
  async function userWithPhotos(count) {
    const session = await createSession();
    const jpeg = await images.jpeg(200, 200);
    const photos = [];
    for (let i = 0; i < count; i += 1)
      photos.push((await upload(session.accessToken, jpeg)).body.data);
    return { ...session, photos };
  }

  it('deletes the file and compacts the remaining positions', async () => {
    const { accessToken, photos } = await userWithPhotos(3);
    const res = await authed(accessToken).delete(`/me/photos/${photos[0].id}`);
    expect(res.status).toBe(204);
    expect(fs.existsSync(fileFor(photos[0].url))).toBe(false);

    const me = await authed(accessToken).get('/me');
    expect(me.body.data.photos.map((p) => [p.id, p.position])).toEqual([
      [photos[1].id, 1],
      [photos[2].id, 2],
    ]);
  });

  it("returns 404 for another user's photo and leaves it alone (IDOR)", async () => {
    const owner = await userWithPhotos(1);
    const attacker = await createSession();
    const res = await authed(attacker.accessToken).delete(`/me/photos/${owner.photos[0].id}`);
    expect(res.status).toBe(404);
    expect(res.body.error.code).toBe('PHOTO_NOT_FOUND');
    expect(fs.existsSync(fileFor(owner.photos[0].url))).toBe(true);

    const reorder = await authed(attacker.accessToken)
      .put('/me/photos/order')
      .send({ photoIds: [owner.photos[0].id] });
    expect(reorder.status).toBe(422);
  });

  it('validates the photo id', async () => {
    const { accessToken } = await createSession();
    const res = await authed(accessToken).delete('/me/photos/abc');
    expect(res.status).toBe(422);
    expect(res.body.error.details[0].path).toBe('id');
  });

  it('reorders when given every photo exactly once', async () => {
    const { accessToken, photos } = await userWithPhotos(3);
    const order = [photos[2].id, photos[0].id, photos[1].id];
    const res = await authed(accessToken).put('/me/photos/order').send({ photoIds: order });
    expect(res.status).toBe(200);
    expect(res.body.data.map((p) => p.id)).toEqual(order);
    expect(res.body.data.map((p) => p.position)).toEqual([1, 2, 3]);

    const partial = await authed(accessToken)
      .put('/me/photos/order')
      .send({ photoIds: [photos[0].id, photos[1].id] });
    expect(partial.status).toBe(422);
    expect(partial.body.error.code).toBe('INVALID_PHOTO_ORDER');

    const dupes = await authed(accessToken)
      .put('/me/photos/order')
      .send({ photoIds: [photos[0].id, photos[0].id, photos[1].id] });
    expect(dupes.status).toBe(422);
  });
});

describe('/uploads static serving', () => {
  it.each([
    '/uploads/',
    '/uploads/..%2f..%2fpackage.json',
    '/uploads/%2e%2e/package.json',
    '/uploads/.env',
    '/uploads/does-not-exist.jpg',
  ])('does not expose %s', async (url) => {
    const res = await request(app).get(url);
    expect([403, 404]).toContain(res.status);
    expect(res.text).not.toContain('bhet-backend');
  });
});
