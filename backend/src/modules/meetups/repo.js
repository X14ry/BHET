'use strict';

/** Data access for meetup_plans. Indexes: idx_meetups_connection_time, idx_meetups_status_time. */
const { pool } = require('../../config/db');

const PLAN_COLUMNS = `
  mp.id, mp.connection_id, mp.proposed_by, mp.venue_id, mp.parent_plan_id, mp.scheduled_at,
  mp.note, mp.status, mp.responded_at, mp.checkin_sent_at, mp.created_at,
  c.user_a_id, c.user_b_id, c.status AS connection_status,
  v.name AS venue_name, v.category AS venue_category, v.public_note AS venue_public_note,
  a.id AS area_id, a.name AS area_name, a.city AS area_city`;

const PLAN_JOINS = `
  FROM meetup_plans mp
  JOIN connections c ON c.id = mp.connection_id
  JOIN venues v ON v.id = mp.venue_id
  JOIN areas a ON a.id = v.area_id`;

const PLAN_SELECT = `SELECT ${PLAN_COLUMNS} ${PLAN_JOINS}`;

/** Serialises plan changes within one connection. */
async function lockConnection(connectionId, db) {
  await db.query('SELECT id FROM connections WHERE id = ? FOR UPDATE', [connectionId]);
}

async function findById(id, db = pool, { forUpdate = false } = {}) {
  const [rows] = await db.query(`${PLAN_SELECT} WHERE mp.id = ?${forUpdate ? ' FOR UPDATE' : ''}`, [
    id,
  ]);
  return rows[0] || null;
}

async function findOpenProposal(connectionId, db = pool) {
  const [rows] = await db.query(
    "SELECT id, proposed_by FROM meetup_plans WHERE connection_id = ? AND status = 'PROPOSED'",
    [connectionId],
  );
  return rows[0] || null;
}

async function insertPlan(
  { connectionId, proposedBy, venueId, scheduledAt, note, parentPlanId },
  db,
) {
  const [result] = await db.query(
    `INSERT INTO meetup_plans (connection_id, proposed_by, venue_id, scheduled_at, note, parent_plan_id)
     VALUES (?, ?, ?, ?, ?, ?)`,
    [connectionId, proposedBy, venueId, scheduledAt, note, parentPlanId],
  );
  return result.insertId;
}

async function setStatus(id, status, db = pool) {
  await db.query(
    'UPDATE meetup_plans SET status = ?, responded_at = CURRENT_TIMESTAMP(3) WHERE id = ?',
    [status, id],
  );
}

/** When a connection ends (unmatch, block, account deletion), its open plans are cancelled. */
async function cancelOpenForConnection(connectionId, db = pool) {
  await db.query(
    `UPDATE meetup_plans SET status = 'CANCELLED', responded_at = CURRENT_TIMESTAMP(3)
     WHERE connection_id = ? AND status IN ('PROPOSED', 'ACCEPTED')`,
    [connectionId],
  );
}

async function listForConnection(connectionId, db = pool) {
  const [rows] = await db.query(
    `${PLAN_SELECT} WHERE mp.connection_id = ? ORDER BY mp.scheduled_at DESC, mp.id DESC`,
    [connectionId],
  );
  return rows;
}

/** The user's plans in ACTIVE connections with the other person's display name. */
async function listForUser(userId, { statuses }, db = pool) {
  const params = [userId, userId, userId, userId];
  let filter = '';
  if (statuses) {
    filter = ' AND mp.status IN (?)';
    params.push(statuses);
  }
  const [rows] = await db.query(
    `SELECT ${PLAN_COLUMNS},
            IF(c.user_a_id = ?, c.user_b_id, c.user_a_id) AS other_id,
            op.display_name AS other_display_name
     ${PLAN_JOINS}
     LEFT JOIN profiles op ON op.user_id = IF(c.user_a_id = ?, c.user_b_id, c.user_a_id)
     WHERE (c.user_a_id = ? OR c.user_b_id = ?) AND c.status = 'ACTIVE'${filter}
     ORDER BY mp.scheduled_at ASC, mp.id ASC`,
    params,
  );
  return rows;
}

/** ACCEPTED plans that started `delayMinutes` ago (within the last day) and got no check-in yet. */
async function dueForCheckin(delayMinutes, limit, db = pool) {
  const [rows] = await db.query(
    `SELECT mp.id, mp.connection_id, c.user_a_id, c.user_b_id
     FROM meetup_plans mp JOIN connections c ON c.id = mp.connection_id AND c.status = 'ACTIVE'
     WHERE mp.status = 'ACCEPTED' AND mp.checkin_sent_at IS NULL
       AND mp.scheduled_at <= CURRENT_TIMESTAMP(3) - INTERVAL ? MINUTE
       AND mp.scheduled_at > CURRENT_TIMESTAMP(3) - INTERVAL 1 DAY
     ORDER BY mp.scheduled_at LIMIT ?`,
    [delayMinutes, limit],
  );
  return rows;
}

/** Marks the check-in as sent; false if another sweep already claimed it. */
async function claimCheckin(id, db = pool) {
  const [result] = await db.query(
    'UPDATE meetup_plans SET checkin_sent_at = CURRENT_TIMESTAMP(3) WHERE id = ? AND checkin_sent_at IS NULL',
    [id],
  );
  return result.affectedRows === 1;
}

module.exports = {
  lockConnection,
  findById,
  findOpenProposal,
  insertPlan,
  setStatus,
  cancelOpenForConnection,
  listForConnection,
  listForUser,
  dueForCheckin,
  claimCheckin,
};
