'use strict';

/** Data access for profiles, user_interests and photos. */
const { pool } = require('../../config/db');

// ---------- profile ----------

/** Serialises profile/interest/photo writes of one user (lock the users row). */
async function lockUser(userId, db) {
  await db.query('SELECT id FROM users WHERE id = ? FOR UPDATE', [userId]);
}

async function ensureProfile(userId, db = pool) {
  await db.query('INSERT IGNORE INTO profiles (user_id) VALUES (?)', [userId]);
}

async function findProfile(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT p.user_id, p.display_name, p.gender, p.bio, p.intention, p.area_id, p.show_area,
            p.profile_complete, a.name AS area_name, a.city AS area_city
     FROM profiles p LEFT JOIN areas a ON a.id = p.area_id
     WHERE p.user_id = ?`,
    [userId],
  );
  return rows[0] || null;
}

const PROFILE_COLUMNS = {
  displayName: 'display_name',
  gender: 'gender',
  bio: 'bio',
  intention: 'intention',
  areaId: 'area_id',
  showArea: 'show_area',
};

/** Updates only the given fields. Column names come from the fixed map above, never from input. */
async function updateProfileFields(userId, fields, db = pool) {
  // Own keys only: `in` would also accept inherited names such as "constructor".
  const entries = Object.entries(fields).filter(([key]) => Object.hasOwn(PROFILE_COLUMNS, key));
  if (entries.length === 0) return;
  const assignments = entries.map(([key]) => `${PROFILE_COLUMNS[key]} = ?`).join(', ');
  const values = entries.map(([key, value]) => (key === 'showArea' ? Number(value) : value));
  await db.query(`UPDATE profiles SET ${assignments} WHERE user_id = ?`, [...values, userId]);
}

async function setProfileComplete(userId, complete, db = pool) {
  await db.query('UPDATE profiles SET profile_complete = ? WHERE user_id = ?', [
    complete ? 1 : 0,
    userId,
  ]);
}

// ---------- interests ----------

async function listUserInterests(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT i.id, i.name, i.category FROM user_interests ui
     JOIN interests i ON i.id = ui.interest_id
     WHERE ui.user_id = ? ORDER BY i.category, i.name`,
    [userId],
  );
  return rows;
}

async function replaceUserInterests(userId, interestIds, db) {
  await db.query('DELETE FROM user_interests WHERE user_id = ?', [userId]);
  if (interestIds.length > 0) {
    await db.query('INSERT INTO user_interests (user_id, interest_id) VALUES ?', [
      interestIds.map((id) => [userId, id]),
    ]);
  }
}

// ---------- photos ----------

async function listPhotos(userId, db = pool) {
  const [rows] = await db.query(
    'SELECT id, url, storage_key, position FROM photos WHERE user_id = ? ORDER BY position, id',
    [userId],
  );
  return rows;
}

async function countPhotos(userId, db = pool) {
  const [rows] = await db.query('SELECT COUNT(*) AS n FROM photos WHERE user_id = ?', [userId]);
  return rows[0].n;
}

async function insertPhoto({ userId, url, storageKey, position }, db) {
  const [result] = await db.query(
    'INSERT INTO photos (user_id, url, storage_key, position) VALUES (?, ?, ?, ?)',
    [userId, url, storageKey, position],
  );
  return result.insertId;
}

/** Owner-scoped lookup: another user's photo id returns null (reported as 404). */
async function findPhotoForUser(photoId, userId, db = pool) {
  const [rows] = await db.query(
    'SELECT id, url, storage_key, position FROM photos WHERE id = ? AND user_id = ?',
    [photoId, userId],
  );
  return rows[0] || null;
}

async function deletePhoto(photoId, userId, db) {
  await db.query('DELETE FROM photos WHERE id = ? AND user_id = ?', [photoId, userId]);
}

/** Sets positions 1..n in the given order (ids must all belong to the user). */
async function setPhotoPositions(userId, orderedIds, db) {
  for (const [index, id] of orderedIds.entries()) {
    await db.query('UPDATE photos SET position = ? WHERE id = ? AND user_id = ?', [
      index + 1,
      id,
      userId,
    ]);
  }
}

module.exports = {
  lockUser,
  ensureProfile,
  findProfile,
  updateProfileFields,
  setProfileComplete,
  listUserInterests,
  replaceUserInterests,
  listPhotos,
  countPhotos,
  insertPhoto,
  findPhotoForUser,
  deletePhoto,
  setPhotoPositions,
};
