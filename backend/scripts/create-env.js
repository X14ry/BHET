'use strict';

/**
 * `npm run setup:env`
 * Creates backend/.env and backend/.env.test from .env.example with freshly
 * generated JWT secrets. Existing files are never overwritten.
 *
 * Optional: pass the MySQL app password to fill DB_PASSWORD in both files:
 *   npm run setup:env -- --db-password=yourPassword
 */
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ROOT = path.resolve(__dirname, '..');
const EXAMPLE = path.join(ROOT, '.env.example');

const passwordArg = process.argv.find((arg) => arg.startsWith('--db-password='));
const dbPassword = passwordArg ? passwordArg.slice('--db-password='.length) : '';

function secret() {
  return crypto.randomBytes(48).toString('hex');
}

function setValue(content, key, value) {
  const line = new RegExp(`^${key}=.*$`, 'm');
  return content.replace(line, `${key}=${value}`);
}

function build(overrides) {
  let content = fs.readFileSync(EXAMPLE, 'utf8');
  for (const [key, value] of Object.entries(overrides)) {
    content = setValue(content, key, value);
  }
  return content;
}

function writeIfMissing(fileName, overrides) {
  const target = path.join(ROOT, fileName);
  if (fs.existsSync(target)) {
    console.log(`${fileName} already exists; left unchanged.`);
    return;
  }
  fs.writeFileSync(target, build(overrides), { encoding: 'utf8', mode: 0o600 });
  console.log(`Created ${fileName}`);
}

writeIfMissing('.env', {
  JWT_ACCESS_SECRET: secret(),
  JWT_REFRESH_SECRET: secret(),
  DB_PASSWORD: dbPassword,
});

writeIfMissing('.env.test', {
  NODE_ENV: 'test',
  PORT: '4001',
  LOG_LEVEL: 'silent',
  DB_NAME: 'bhet_test',
  BCRYPT_COST: '10',
  UPLOAD_DIR: 'uploads-test',
  PUBLIC_BASE_URL: 'http://localhost:4001',
  JWT_ACCESS_SECRET: secret(),
  JWT_REFRESH_SECRET: secret(),
  DB_PASSWORD: dbPassword,
});

if (!dbPassword) {
  console.log('Remember to set DB_PASSWORD in .env and .env.test.');
}
