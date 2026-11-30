'use strict';

const { pool } = require('../../config/db');

/** Moderation queue, newest first (or one report by `id`). Index: idx_reports_status_created. */
async function listReports({ id, status, limit, beforeId }, db = pool) {
  const where = [];
  const params = [];
  if (id) {
    where.push('r.id = ?');
    params.push(id);
  }
  if (status) {
    where.push('r.status = ?');
    params.push(status);
  }
  if (beforeId) {
    where.push('r.id < ?');
    params.push(beforeId);
  }
  params.push(limit);
  const [rows] = await db.query(
    `SELECT r.id, r.reason, r.details, r.status, r.connection_id, r.created_at,
            r.reviewed_by, r.reviewed_at,
            r.reporter_id, rp.display_name AS reporter_name,
            r.reported_id, rd.display_name AS reported_name,
            ru.email AS reported_email, ru.status AS reported_status,
            (SELECT COUNT(*) FROM reports r2 WHERE r2.reported_id = r.reported_id) AS reports_against_user
     FROM reports r
     LEFT JOIN profiles rp ON rp.user_id = r.reporter_id
     LEFT JOIN profiles rd ON rd.user_id = r.reported_id
     LEFT JOIN users ru ON ru.id = r.reported_id
     ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
     ORDER BY r.id DESC LIMIT ?`,
    params,
  );
  return rows;
}

async function findReport(id, db = pool) {
  const [rows] = await db.query('SELECT id, status FROM reports WHERE id = ? FOR UPDATE', [id]);
  return rows[0] || null;
}

async function setReportStatus(id, status, reviewerId, db = pool) {
  await db.query(
    'UPDATE reports SET status = ?, reviewed_by = ?, reviewed_at = CURRENT_TIMESTAMP(3) WHERE id = ?',
    [status, reviewerId, id],
  );
}

async function findUserForUpdate(id, db) {
  const [rows] = await db.query('SELECT id, role, status FROM users WHERE id = ? FOR UPDATE', [id]);
  return rows[0] || null;
}

async function setUserStatus(id, status, db) {
  await db.query('UPDATE users SET status = ? WHERE id = ?', [status, id]);
}

/** The user's ACTIVE connections (their partners' apps should drop them while suspended). */
async function activeConnections(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT id, IF(user_a_id = ?, user_b_id, user_a_id) AS other_id FROM connections
     WHERE (user_a_id = ? OR user_b_id = ?) AND status = 'ACTIVE'`,
    [userId, userId, userId],
  );
  return rows;
}

module.exports = {
  listReports,
  findReport,
  setReportStatus,
  findUserForUpdate,
  setUserStatus,
  activeConnections,
};
