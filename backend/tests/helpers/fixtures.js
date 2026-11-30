'use strict';

/**
 * Fast fixtures for discovery/interaction/connection tests: users are inserted
 * directly (complete profiles, interests, preferences) and get an access token
 * signed for them. Auth itself is covered by auth.test.js.
 */
const { pool } = require('../../src/config/db');
const tokens = require('../../src/utils/tokens');
const { dobYearsAgo } = require('./auth');

let catalog;
async function loadCatalog() {
  if (!catalog) {
    const [areas] = await pool.query('SELECT id, name FROM areas');
    const [interests] = await pool.query('SELECT id, name FROM interests');
    catalog = {
      area: new Map(areas.map((row) => [row.name, row.id])),
      interest: new Map(interests.map((row) => [row.name, row.id])),
    };
  }
  return catalog;
}

const lookup = (map, name) => {
  if (!map.has(name)) throw new Error(`Unknown catalog name in fixture: ${name}`);
  return map.get(name);
};

let sequence = 0;

/**
 * Inserts a user and returns `{ id, token }`.
 * `age` is exact (birthday 30 days ago). `prefs` is optional discovery
 * preferences ({ intentionFilter, ageMin, ageMax, maxDistanceKm, showGender }).
 */
async function makeUser({
  displayName = 'Test User',
  gender = 'WOMAN',
  intention = 'FRIENDS',
  area = 'Jawalakhel',
  interests = ['Hiking', 'Music', 'Coffee'],
  age = 25,
  bio = null,
  showArea = true,
  complete = true,
  status = 'ACTIVE',
  verified = true,
  minutesSinceActive = 0,
  prefs = null,
} = {}) {
  const { area: areas, interest } = await loadCatalog();
  sequence += 1;
  const [result] = await pool.query(
    `INSERT INTO users (email, password_hash, date_of_birth, email_verified, status, last_active_at)
     VALUES (?, 'fixture-no-login', ?, ?, ?, CURRENT_TIMESTAMP(3) - INTERVAL ? MINUTE)`,
    [
      `fixture.${Date.now().toString(36)}.${sequence}@example.test`,
      dobYearsAgo(age, -30),
      verified ? 1 : 0,
      status,
      minutesSinceActive,
    ],
  );
  const id = result.insertId;

  await pool.query(
    `INSERT INTO profiles (user_id, display_name, gender, bio, intention, area_id, show_area, profile_complete)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      id,
      displayName,
      gender,
      bio,
      intention,
      lookup(areas, area),
      showArea ? 1 : 0,
      complete ? 1 : 0,
    ],
  );
  if (interests.length > 0) {
    await pool.query('INSERT INTO user_interests (user_id, interest_id) VALUES ?', [
      interests.map((name) => [id, lookup(interest, name)]),
    ]);
  }
  if (prefs) {
    await pool.query(
      `INSERT INTO discovery_preferences
         (user_id, intention_filter, age_min, age_max, max_distance_km, show_gender)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [
        id,
        prefs.intentionFilter ?? intention,
        prefs.ageMin ?? 18,
        prefs.ageMax ?? 99,
        prefs.maxDistanceKm ?? null,
        prefs.showGender ? JSON.stringify(prefs.showGender) : null,
      ],
    );
  }
  return { id, token: tokens.signAccessToken(id) };
}

/**
 * Removes every user (cascades to all user data), plus reports and audit
 * rows: by design those survive a user's deletion in anonymised form, so
 * they would otherwise leak between tests. Test files run one at a time.
 */
async function resetUsers() {
  await pool.query('DELETE FROM reports');
  await pool.query('DELETE FROM audit_log');
  await pool.query('DELETE FROM users');
}

async function block(blockerId, blockedId) {
  await pool.query('INSERT INTO blocks (blocker_id, blocked_id) VALUES (?, ?)', [
    blockerId,
    blockedId,
  ]);
}

async function addPhoto(userId, position = 1) {
  const key = `${String(userId).padStart(8, '0')}${'0'.repeat(23)}${position}.jpg`;
  await pool.query('INSERT INTO photos (user_id, url, storage_key, position) VALUES (?, ?, ?, ?)', [
    userId,
    `/uploads/${key}`,
    key,
    position,
  ]);
}

/** Two users who liked each other through the API: `{ a, b, connectionId }`. */
async function connectedPair(optionsA = {}, optionsB = {}) {
  // Required lazily: helpers/auth loads the app, which this file must not do at import time.
  const { authed } = require('./auth');
  const a = await makeUser({ displayName: 'Asha', ...optionsA });
  const b = await makeUser({ displayName: 'Bibek', ...optionsB });
  await authed(a.token).post('/interactions').send({ toUserId: b.id, type: 'LIKE' });
  const res = await authed(b.token).post('/interactions').send({ toUserId: a.id, type: 'LIKE' });
  if (!res.body.data?.matched) throw new Error(`connectedPair failed: ${res.status} ${res.text}`);
  return { a, b, connectionId: res.body.data.connection.id };
}

async function makeAdmin(options = {}) {
  const admin = await makeUser({ displayName: 'Moderator', ...options });
  await pool.query("UPDATE users SET role = 'ADMIN' WHERE id = ?", [admin.id]);
  return admin;
}

/** An id of a seeded, active venue (by name, or the first one). */
async function venueId(name) {
  const [rows] = name
    ? await pool.query('SELECT id FROM venues WHERE name = ?', [name])
    : await pool.query('SELECT id FROM venues WHERE is_active = 1 ORDER BY id LIMIT 1');
  if (!rows[0]) throw new Error(`No venue ${name || ''}`);
  return rows[0].id;
}

/** ISO time `hours` from now. */
const hoursFromNow = (hours) => new Date(Date.now() + hours * 3_600_000).toISOString();

module.exports = {
  makeUser,
  resetUsers,
  block,
  addPhoto,
  loadCatalog,
  connectedPair,
  makeAdmin,
  venueId,
  hoursFromNow,
};
