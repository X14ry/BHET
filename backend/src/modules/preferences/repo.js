'use strict';

const { pool } = require('../../config/db');

async function findByUserId(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT intention_filter, age_min, age_max, max_distance_km, show_gender
     FROM discovery_preferences WHERE user_id = ?`,
    [userId],
  );
  return rows[0] || null;
}

/** show_gender is a JSON column: mysql2 returns it parsed; we send it as a JSON string. */
async function upsert(userId, prefs, db = pool) {
  await db.query(
    `INSERT INTO discovery_preferences
       (user_id, intention_filter, age_min, age_max, max_distance_km, show_gender)
     VALUES (?, ?, ?, ?, ?, ?) AS new_row
     ON DUPLICATE KEY UPDATE
       intention_filter = new_row.intention_filter,
       age_min = new_row.age_min,
       age_max = new_row.age_max,
       max_distance_km = new_row.max_distance_km,
       show_gender = new_row.show_gender`,
    [
      userId,
      prefs.intentionFilter,
      prefs.ageMin,
      prefs.ageMax,
      prefs.maxDistanceKm,
      prefs.showGender === null ? null : JSON.stringify(prefs.showGender),
    ],
  );
}

module.exports = { findByUserId, upsert };
