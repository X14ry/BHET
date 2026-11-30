'use strict';

/** Data access for messages. Index: idx_messages_connection_id (connection_id, id). */
const { pool } = require('../../config/db');

const MESSAGE_COLUMNS = 'id, connection_id, sender_id, body, client_id, read_at, created_at';

/**
 * The connection, if `userId` is one of its two users, the connection is
 * ACTIVE, and both users are ACTIVE. Returns { id, other_id } or null.
 */
async function findActiveConnectionFor(connectionId, userId, db = pool) {
  const [rows] = await db.query(
    `SELECT c.id, IF(c.user_a_id = ?, c.user_b_id, c.user_a_id) AS other_id
     FROM connections c
     JOIN users ua ON ua.id = c.user_a_id AND ua.status = 'ACTIVE'
     JOIN users ub ON ub.id = c.user_b_id AND ub.status = 'ACTIVE'
     WHERE c.id = ? AND c.status = 'ACTIVE' AND (c.user_a_id = ? OR c.user_b_id = ?)`,
    [userId, connectionId, userId, userId],
  );
  return rows[0] || null;
}

/** Newest first, `limit` rows, optionally only ids below `beforeId`. */
async function listMessages(connectionId, { limit, beforeId }, db = pool) {
  const params = [connectionId];
  let where = 'connection_id = ?';
  if (beforeId) {
    where += ' AND id < ?';
    params.push(beforeId);
  }
  params.push(limit);
  const [rows] = await db.query(
    `SELECT ${MESSAGE_COLUMNS} FROM messages WHERE ${where} ORDER BY id DESC LIMIT ?`,
    params,
  );
  return rows;
}

async function insertMessage({ connectionId, senderId, body, clientId }, db = pool) {
  const [result] = await db.query(
    'INSERT INTO messages (connection_id, sender_id, body, client_id) VALUES (?, ?, ?, ?)',
    [connectionId, senderId, body, clientId],
  );
  return result.insertId;
}

async function findById(id, db = pool) {
  const [rows] = await db.query(`SELECT ${MESSAGE_COLUMNS} FROM messages WHERE id = ?`, [id]);
  return rows[0] || null;
}

/** The earlier send with the same client id (retry of an optimistic send). */
async function findBySenderClientId(senderId, clientId, db = pool) {
  const [rows] = await db.query(
    `SELECT ${MESSAGE_COLUMNS} FROM messages WHERE sender_id = ? AND client_id = ?`,
    [senderId, clientId],
  );
  return rows[0] || null;
}

/**
 * Marks the other user's unread messages as read (all, or up to and including
 * `upToId`). Returns { updated, lastReadId }.
 */
async function markRead(connectionId, readerId, upToId, db = pool) {
  const params = [connectionId, readerId];
  let limit = '';
  if (upToId) {
    limit = ' AND id <= ?';
    params.push(upToId);
  }
  const [result] = await db.query(
    `UPDATE messages SET read_at = CURRENT_TIMESTAMP(3)
     WHERE connection_id = ? AND sender_id <> ? AND read_at IS NULL${limit}`,
    params,
  );
  const [rows] = await db.query(
    `SELECT MAX(id) AS last_read_id, MAX(read_at) AS read_at FROM messages
     WHERE connection_id = ? AND sender_id <> ? AND read_at IS NOT NULL${limit}`,
    params,
  );
  return {
    updated: result.affectedRows,
    lastReadId: rows[0].last_read_id,
    readAt: rows[0].read_at,
  };
}

module.exports = {
  findActiveConnectionFor,
  listMessages,
  insertMessage,
  findById,
  findBySenderClientId,
  markRead,
};
