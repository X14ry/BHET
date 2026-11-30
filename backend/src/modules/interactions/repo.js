'use strict';

const { pool } = require('../../config/db');

/**
 * Locks both users' rows in ascending id order. Every interaction between the
 * same two people takes these locks in the same order, so two simultaneous
 * likes run one after the other (no deadlock, no missed match).
 */
async function lockPair(userA, userB, db) {
  await db.query('SELECT id FROM users WHERE id IN (?, ?) ORDER BY id FOR UPDATE', [userA, userB]);
}

/** Target as seen by the actor: exists, status, profile completeness. */
async function findTarget(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT u.id, u.status, u.email_verified, COALESCE(p.profile_complete, 0) AS profile_complete,
            p.intention
     FROM users u LEFT JOIN profiles p ON p.user_id = u.id WHERE u.id = ?`,
    [userId],
  );
  return rows[0] || null;
}

/**
 * Plain read. The caller runs under READ COMMITTED after `lockPair`, so this
 * sees the other user's committed like without taking gap locks.
 */
async function findInteraction(fromUserId, toUserId, db) {
  const [rows] = await db.query(
    'SELECT id, type FROM interactions WHERE from_user_id = ? AND to_user_id = ?',
    [fromUserId, toUserId],
  );
  return rows[0] || null;
}

async function insertInteraction(fromUserId, toUserId, type, db) {
  await db.query('INSERT INTO interactions (from_user_id, to_user_id, type) VALUES (?, ?, ?)', [
    fromUserId,
    toUserId,
    type,
  ]);
}

async function updateInteractionType(id, type, db) {
  await db.query('UPDATE interactions SET type = ? WHERE id = ?', [type, id]);
}

/** LIKEs sent in the last 24 hours (rolling window). */
async function countRecentLikes(fromUserId, db = pool) {
  const [rows] = await db.query(
    `SELECT COUNT(*) AS n FROM interactions
     WHERE from_user_id = ? AND type = 'LIKE' AND created_at > CURRENT_TIMESTAMP(3) - INTERVAL 1 DAY`,
    [fromUserId],
  );
  return rows[0].n;
}

module.exports = {
  lockPair,
  findTarget,
  findInteraction,
  insertInteraction,
  updateInteractionType,
  countRecentLikes,
};
