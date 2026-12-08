'use strict';

/**
 * Profile photos for the 40 demo accounts, from a folder you supply.
 *
 *   npm run demo:photos -- --list       who is who (number, name, gender), to pick faces
 *   npm run demo:photos -- <folder>     attach <folder>/01.jpg ... 40.jpg
 *
 * Name each image after its demo number: 07.jpg goes to demo07@demo.bhet.test
 * (Pratima). jpg, jpeg, png and webp are accepted; numbers without an image
 * are left as they are. Each image goes through the normal upload pipeline
 * (EXIF/GPS stripped, resized, stored under a random key) and REPLACES that
 * demo account's photos, so re-running is safe.
 *
 * Use only images you are allowed to use and that show nobody real, such as
 * AI-generated faces from https://generated.photos (free with a visible
 * attribution link; README -> Demo accounts). Never runs with
 * NODE_ENV=production, and only touches @demo.bhet.test accounts.
 */
const fs = require('fs/promises');
const path = require('path');
const { env } = require('../src/config/env');
const { pool, closePool } = require('../src/config/db');
const { describeDbError } = require('../src/utils/dbErrors');
const photoService = require('../src/modules/profiles/photoService');
const repo = require('../src/modules/profiles/repo');
const { PEOPLE, DEMO_COUNT, DEMO_EMAIL_DOMAIN } = require('../db/seeds/002_demo_users');

const IMAGE_NAME = /^(\d{1,2})\.(jpe?g|png|webp)$/i;
const pad = (n) => String(n).padStart(2, '0');
const demoEmail = (n) => `demo${pad(n)}@${DEMO_EMAIL_DOMAIN}`;

/**
 * Picks the images to use from a folder listing: { byNumber: Map<n, file>, skipped: [reasons] }.
 * Other files are skipped with a reason; two images for one number is an error.
 */
function matchFiles(fileNames) {
  const byNumber = new Map();
  const skipped = [];
  for (const name of fileNames) {
    const match = IMAGE_NAME.exec(name);
    if (!match) {
      skipped.push(`${name}: not named like 07.jpg`);
      continue;
    }
    const n = Number(match[1]);
    if (n < 1 || n > DEMO_COUNT) {
      skipped.push(`${name}: there is no demo account ${pad(n)} (1-${DEMO_COUNT})`);
      continue;
    }
    if (byNumber.has(n)) {
      throw new Error(`Two images for demo ${pad(n)}: ${byNumber.get(n)} and ${name}`);
    }
    byNumber.set(n, name);
  }
  return { byNumber, skipped };
}

/** Replaces the photos of the demo accounts that have an image in `folder`. */
async function attachDemoPhotos({ folder, log = console.log }) {
  if (env.NODE_ENV === 'production') {
    throw new Error('Demo photos are never added with NODE_ENV=production.');
  }
  const { byNumber, skipped } = matchFiles(await fs.readdir(folder));
  for (const reason of skipped) log(`  skipped ${reason}`);
  let attached = 0;
  const missing = [];
  for (const [n, file] of [...byNumber].sort((a, b) => a[0] - b[0])) {
    const [rows] = await pool.query('SELECT id FROM users WHERE email = ?', [demoEmail(n)]);
    if (!rows[0]) {
      missing.push(pad(n));
      continue;
    }
    const userId = rows[0].id;
    for (const old of await repo.listPhotos(userId)) {
      await photoService.deletePhoto(userId, old.id);
    }
    const buffer = await fs.readFile(path.join(folder, file));
    await photoService.addPhoto(userId, { buffer });
    attached += 1;
    log(`  demo${pad(n)} ${PEOPLE[n - 1][0]}: ${file}`);
  }
  if (missing.length) {
    log(`  not found (run "npm run seed" first): demo ${missing.join(', ')}`);
  }
  return { attached, missing, skipped };
}

function printList() {
  console.log('No.  Email                        Name        Gender');
  PEOPLE.slice(0, DEMO_COUNT).forEach(([name, gender], i) => {
    console.log(`${pad(i + 1)}   ${demoEmail(i + 1).padEnd(28)} ${name.padEnd(11)} ${gender}`);
  });
  console.log('\nAll demo users are 18-35. Save each image as <No.>.jpg, e.g. 01.jpg for Aarav.');
}

async function main() {
  const args = process.argv.slice(2);
  if (args.includes('--list')) return printList();
  const folder = args.find((arg) => !arg.startsWith('--'));
  if (!folder) {
    console.error('Usage: npm run demo:photos -- --list | <folder with 01.jpg ... 40.jpg>');
    process.exitCode = 1;
    return;
  }
  try {
    const { attached } = await attachDemoPhotos({ folder: path.resolve(folder) });
    console.log(`Done: ${attached} demo account(s) now have a photo.`);
  } catch (err) {
    console.error(err.code ? describeDbError(err, env) : err.message);
    process.exitCode = 1;
  } finally {
    await closePool();
  }
}

if (require.main === module) main();

module.exports = { matchFiles, attachDemoPhotos };
