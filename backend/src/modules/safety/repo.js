'use strict';

/** Data access for blocks and reports. */
const { pool } = require('../../config/db');

async function isBlockedEitherWay(userA, userB, db = pool) {
  const [rows] = await db.query(
    `SELECT 1 FROM blocks
     WHERE (blocker_id = ? AND blocked_id = ?) OR (blocker_id = ? AND blocked_id = ?)
     LIMIT 1`,
    [userA, userB, userB, userA],
  );
  return rows.length > 0;
}

/** Returns true when a new block row was created (false if it already existed). */
async function insertBlock(blockerId, blockedId, db) {
  const [result] = await db.query(
    'INSERT IGNORE INTO blocks (blocker_id, blocked_id) VALUES (?, ?)',
    [blockerId, blockedId],
  );
  return result.affectedRows === 1;
}

async function deleteBlock(blockerId, blockedId, db = pool) {
  const [result] = await db.query('DELETE FROM blocks WHERE blocker_id = ? AND blocked_id = ?', [
    blockerId,
    blockedId,
  ]);
  return result.affectedRows === 1;
}

async function listBlocked(blockerId, db = pool) {
  const [rows] = await db.query(
    `SELECT b.blocked_id, b.created_at, p.display_name
     FROM blocks b LEFT JOIN profiles p ON p.user_id = b.blocked_id
     WHERE b.blocker_id = ? ORDER BY b.created_at DESC, b.blocked_id DESC`,
    [blockerId],
  );
  return rows;
}

async function userExists(userId, db = pool) {
  const [rows] = await db.query('SELECT id FROM users WHERE id = ?', [userId]);
  return rows.length > 0;
}

/** True if the connection is between exactly these two users (any status). */
async function connectionBetween(connectionId, userA, userB, db = pool) {
  const [rows] = await db.query(
    `SELECT 1 FROM connections
     WHERE id = ? AND ((user_a_id = ? AND user_b_id = ?) OR (user_a_id = ? AND user_b_id = ?))`,
    [connectionId, userA, userB, userB, userA],
  );
  return rows.length > 0;
}

/** Reports filed in the last hour. Index: idx_reports_reporter_created. */
async function countRecentReports(reporterId, db = pool) {
  const [rows] = await db.query(
    `SELECT COUNT(*) AS n FROM reports
     WHERE reporter_id = ? AND created_at > CURRENT_TIMESTAMP(3) - INTERVAL 1 HOUR`,
    [reporterId],
  );
  return rows[0].n;
}

async function insertReport({ reporterId, reportedId, connectionId, reason, details }, db) {
  const [result] = await db.query(
    `INSERT INTO reports (reporter_id, reported_id, connection_id, reason, details)
     VALUES (?, ?, ?, ?, ?)`,
    [reporterId, reportedId, connectionId, reason, details],
  );
  return result.insertId;
}

module.exports = {
  isBlockedEitherWay,
  insertBlock,
  deleteBlock,
  listBlocked,
  userExists,
  connectionBetween,
  countRecentReports,
  insertReport,
};
