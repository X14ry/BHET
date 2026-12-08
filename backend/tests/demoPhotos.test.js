'use strict';

const fs = require('fs');
const os = require('os');
const path = require('path');
const sharp = require('sharp');
const { env } = require('../src/config/env');
const { pool, closePool } = require('../src/config/db');
const { matchFiles, attachDemoPhotos } = require('../scripts/demo-photos');
const { makeUser, resetUsers } = require('./helpers/fixtures');

let folder;
const quiet = () => {};

async function face(file, color) {
  await sharp({ create: { width: 64, height: 64, channels: 3, background: color } })
    .jpeg()
    .toFile(path.join(folder, file));
}

async function photosOf(userId) {
  const [rows] = await pool.query(
    'SELECT position, storage_key FROM photos WHERE user_id = ? ORDER BY position',
    [userId],
  );
  return rows;
}

beforeEach(async () => {
  await resetUsers();
  folder = fs.mkdtempSync(path.join(os.tmpdir(), 'bhet-demo-photos-'));
});
afterEach(() => fs.rmSync(folder, { recursive: true, force: true }));
afterAll(async () => {
  fs.rmSync(env.UPLOAD_DIR_ABS, { recursive: true, force: true });
  await closePool();
});

describe('matchFiles', () => {
  it('maps 01.jpg ... 40.webp to demo numbers and skips the rest', () => {
    const { byNumber, skipped } = matchFiles([
      '01.jpg',
      '7.PNG',
      '40.webp',
      '41.jpg',
      'notes.txt',
      'face.jpg',
    ]);
    expect([...byNumber]).toEqual([
      [1, '01.jpg'],
      [7, '7.PNG'],
      [40, '40.webp'],
    ]);
    expect(skipped).toHaveLength(3);
    expect(() => matchFiles(['07.jpg', '7.png'])).toThrow(/Two images for demo 07/);
  });
});

describe('attachDemoPhotos', () => {
  it('gives demo accounts their photo, replacing old ones, and touches nobody else', async () => {
    const demo = await makeUser({ gender: 'WOMAN' });
    await pool.query('UPDATE users SET email = ? WHERE id = ?', ['demo07@demo.bhet.test', demo.id]);
    const other = await makeUser();
    await face('07.jpg', '#c08060');
    await face('08.jpg', '#806040'); // no demo08 account in this database

    const first = await attachDemoPhotos({ folder, log: quiet });
    expect(first).toMatchObject({ attached: 1, missing: ['08'] });
    const [before] = await photosOf(demo.id);
    expect(before.position).toBe(1);
    expect(fs.existsSync(path.join(env.UPLOAD_DIR_ABS, before.storage_key))).toBe(true);

    // Running it again replaces the photo instead of adding a second one.
    await attachDemoPhotos({ folder, log: quiet });
    const after = await photosOf(demo.id);
    expect(after).toHaveLength(1);
    expect(after[0].storage_key).not.toBe(before.storage_key);
    expect(fs.existsSync(path.join(env.UPLOAD_DIR_ABS, before.storage_key))).toBe(false);
    expect(await photosOf(other.id)).toEqual([]);
  });
});
