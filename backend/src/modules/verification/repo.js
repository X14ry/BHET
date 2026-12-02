'use strict';

const { pool } = require('../../config/db');

const COLUMNS = 'user_id, status, selfie_done_at, id_document_done_at, submitted_at, reviewed_at';

/** Step name in the API → its column. */
const STEP_COLUMNS = Object.freeze({
  selfie: 'selfie_done_at',
  'id-document': 'id_document_done_at',
});

async function find(userId, db = pool) {
  const [rows] = await db.query(`SELECT ${COLUMNS} FROM identity_verifications WHERE user_id = ?`, [
    userId,
  ]);
  return rows[0] || null;
}

/** Locks the user's row (creating it first), so parallel calls run one after another. */
async function findForUpdate(userId, db) {
  await db.query('INSERT IGNORE INTO identity_verifications (user_id) VALUES (?)', [userId]);
  const [rows] = await db.query(
    `SELECT ${COLUMNS} FROM identity_verifications WHERE user_id = ? FOR UPDATE`,
    [userId],
  );
  return rows[0];
}

async function markStep(userId, step, db) {
  const column = STEP_COLUMNS[step];
  await db.query(
    `UPDATE identity_verifications SET ${column} = CURRENT_TIMESTAMP(3) WHERE user_id = ?`,
    [userId],
  );
}

async function submit(userId, db) {
  await db.query(
    `UPDATE identity_verifications
     SET status = 'PENDING', submitted_at = CURRENT_TIMESTAMP(3), reviewed_at = NULL, reviewed_by = NULL
     WHERE user_id = ?`,
    [userId],
  );
}

/** VERIFIED keeps the steps; REJECTED clears them so the user does them again. */
async function review(userId, status, adminId, db) {
  const clearSteps =
    status === 'REJECTED' ? ', selfie_done_at = NULL, id_document_done_at = NULL' : '';
  await db.query(
    `UPDATE identity_verifications
     SET status = ?, reviewed_at = CURRENT_TIMESTAMP(3), reviewed_by = ?${clearSteps}
     WHERE user_id = ?`,
    [status, adminId, userId],
  );
}

module.exports = { STEP_COLUMNS, find, findForUpdate, markStep, submit, review };
