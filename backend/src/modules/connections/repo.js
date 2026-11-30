'use strict';

/**
 * Data access for connections. Pairs are stored with user_a_id < user_b_id
 * (`orderedPair`), so the UNIQUE key (user_a_id, user_b_id) guarantees one row
 * per pair however the two users race.
 */
const { pool } = require('../../config/db');

const orderedPair = (x, y) => (x < y ? [x, y] : [y, x]);

/** Columns describing "the other user" of connection `c` for viewer `?` (bound as `otherOf`). */
const OTHER_USER_SELECT = `
  c.id, c.intention, c.status, c.created_at,
  o.id AS other_id, o.status AS other_status,
  TIMESTAMPDIFF(YEAR, o.date_of_birth, UTC_DATE()) AS other_age,
  p.display_name, p.intention AS other_intention, p.show_area,
  a.name AS area_name, a.city AS area_city`;

const OTHER_USER_JOINS = `
  JOIN users o ON o.id = IF(c.user_a_id = ?, c.user_b_id, c.user_a_id)
  LEFT JOIN profiles p ON p.user_id = o.id
  LEFT JOIN areas a ON a.id = p.area_id`;

/** Active connections of `userId` with the other user, last message and unread count. */
async function listActive(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT ${OTHER_USER_SELECT},
       (SELECT ph.url FROM photos ph WHERE ph.user_id = o.id ORDER BY ph.position LIMIT 1) AS photo_url,
       lm.id AS last_message_id, lm.body AS last_message_body,
       lm.sender_id AS last_message_sender_id, lm.created_at AS last_message_created_at,
       (SELECT COUNT(*) FROM messages m
        WHERE m.connection_id = c.id AND m.sender_id <> ? AND m.read_at IS NULL) AS unread_count
     FROM connections c
     ${OTHER_USER_JOINS}
     LEFT JOIN messages lm ON lm.id = (SELECT MAX(m2.id) FROM messages m2 WHERE m2.connection_id = c.id)
     WHERE (c.user_a_id = ? OR c.user_b_id = ?) AND c.status = 'ACTIVE' AND o.status = 'ACTIVE'
     ORDER BY COALESCE(lm.created_at, c.created_at) DESC, c.id DESC`,
    [userId, userId, userId, userId],
  );
  return rows;
}

/** The connection if `userId` is one of its two users (any status), else null. */
async function findForParticipant(connectionId, userId, db = pool) {
  const [rows] = await db.query(
    `SELECT ${OTHER_USER_SELECT},
       (SELECT COUNT(*) FROM messages m WHERE m.connection_id = c.id) AS message_count
     FROM connections c
     ${OTHER_USER_JOINS}
     WHERE c.id = ? AND (c.user_a_id = ? OR c.user_b_id = ?)`,
    [userId, connectionId, userId, userId],
  );
  return rows[0] || null;
}

async function findByPair(x, y, db = pool) {
  const [a, b] = orderedPair(x, y);
  const [rows] = await db.query(
    `SELECT id, user_a_id, user_b_id, intention, status FROM connections
     WHERE user_a_id = ? AND user_b_id = ?`,
    [a, b],
  );
  return rows[0] || null;
}

/** Idempotent: a second insert for the same pair is ignored by the UNIQUE key. */
async function insertIfAbsent(x, y, intention, db) {
  const [a, b] = orderedPair(x, y);
  await db.query(
    'INSERT IGNORE INTO connections (user_a_id, user_b_id, intention) VALUES (?, ?, ?)',
    [a, b, intention],
  );
}

async function setStatus(connectionId, status, db = pool) {
  await db.query('UPDATE connections SET status = ? WHERE id = ?', [status, connectionId]);
}

module.exports = {
  orderedPair,
  listActive,
  findForParticipant,
  findByPair,
  insertIfAbsent,
  setStatus,
};
