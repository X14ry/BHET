'use strict';

/**
 * "When I'm free" (Figma "Availability"): days (Nepal time) and parts of the
 * day. Activities whose sessions fall in them are marked `fitsMyTime`.
 * Saving replaces every slot from today on; past days are dropped.
 */
const { pool, withTransaction } = require('../../config/db');
const { nepalDate } = require('../../utils/nepalTime');

const PARTS = Object.freeze(['MORNING', 'AFTERNOON', 'EVENING']);
const MAX_DAYS_AHEAD = 60;

async function get(userId) {
  const [rows] = await pool.query(
    `SELECT DATE_FORMAT(day, '%Y-%m-%d') AS day, part FROM user_availability
     WHERE user_id = ? AND day >= ? ORDER BY day, FIELD(part, 'MORNING', 'AFTERNOON', 'EVENING')`,
    [userId, nepalDate(new Date())],
  );
  return { slots: rows.map((r) => ({ date: r.day, part: r.part })) };
}

async function replace(userId, slots) {
  const unique = [...new Map(slots.map((s) => [`${s.date}:${s.part}`, s])).values()];
  await withTransaction(async (db) => {
    await db.query('DELETE FROM user_availability WHERE user_id = ?', [userId]);
    if (unique.length > 0) {
      await db.query('INSERT INTO user_availability (user_id, day, part) VALUES ?', [
        unique.map((s) => [userId, s.date, s.part]),
      ]);
    }
  });
  return get(userId);
}

module.exports = { PARTS, MAX_DAYS_AHEAD, get, replace };
