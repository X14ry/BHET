'use strict';

const { pool } = require('../../config/db');

const COLUMNS = 'id, name, phone, email, created_at';

async function listForUser(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT ${COLUMNS} FROM trusted_contacts WHERE user_id = ? ORDER BY id`,
    [userId],
  );
  return rows;
}

/** Locks the user row so two parallel adds can't both pass the "max 3" check. */
async function lockUser(userId, db) {
  await db.query('SELECT id FROM users WHERE id = ? FOR UPDATE', [userId]);
}

async function countForUser(userId, db = pool) {
  const [rows] = await db.query('SELECT COUNT(*) AS n FROM trusted_contacts WHERE user_id = ?', [
    userId,
  ]);
  return rows[0].n;
}

async function insert(userId, { name, phone, email }, db) {
  const [result] = await db.query(
    'INSERT INTO trusted_contacts (user_id, name, phone, email) VALUES (?, ?, ?, ?)',
    [userId, name, phone, email],
  );
  const [rows] = await db.query(`SELECT ${COLUMNS} FROM trusted_contacts WHERE id = ?`, [
    result.insertId,
  ]);
  return rows[0];
}

/** Owner-scoped: returns false for someone else's contact (reported as 404). */
async function remove(userId, contactId, db = pool) {
  const [result] = await db.query('DELETE FROM trusted_contacts WHERE id = ? AND user_id = ?', [
    contactId,
    userId,
  ]);
  return result.affectedRows === 1;
}

module.exports = { listForUser, lockUser, countForUser, insert, remove };
