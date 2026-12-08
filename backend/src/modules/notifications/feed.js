'use strict';

/**
 * The in-app notification list (docs/API.md -> Notifications).
 *
 * `record*` are called by the services right after a change is committed,
 * before the push: they await one small write, never throw (a failure is
 * logged and the request still succeeds), and work whether or not Firebase
 * push is on.
 */
const { pool } = require('../../config/db');
const logger = require('../../config/logger');
const ApiError = require('../../utils/ApiError');
const { textFor } = require('./texts');

const LIST_LIMIT = 50;

async function safely(label, work) {
  try {
    await work();
  } catch (err) {
    logger.error(
      { err: { message: err.message, code: err.code } },
      `Notification (${label}) not saved`,
    );
  }
}

function insert(rows) {
  return pool.query(
    `INSERT INTO notifications
       (user_id, type, actor_id, connection_id, meetup_id, meetup_status, booking_id)
     VALUES ?`,
    [
      rows.map((r) => [
        r.userId,
        r.type,
        r.actorId ?? null,
        r.connectionId ?? null,
        r.meetupId ?? null,
        r.meetupStatus ?? null,
        r.bookingId ?? null,
      ]),
    ],
  );
}

/** One unread row per chat: a new message bumps its count and time. */
function recordMessage({ connectionId, senderId, recipientId }) {
  return safely('message', async () => {
    const [result] = await pool.query(
      `UPDATE notifications
       SET count = count + 1, created_at = CURRENT_TIMESTAMP(3), actor_id = ?
       WHERE user_id = ? AND type = 'CHAT_MESSAGE' AND connection_id = ? AND read_at IS NULL`,
      [senderId, recipientId, connectionId],
    );
    if (result.affectedRows === 0) {
      await insert([
        { userId: recipientId, type: 'CHAT_MESSAGE', actorId: senderId, connectionId },
      ]);
    }
  });
}

function recordConnection({ connectionId, userIds }) {
  return safely('connection', () =>
    insert(
      userIds.map((userId) => ({
        userId,
        type: 'NEW_CONNECTION',
        actorId: userIds.find((id) => id !== userId),
        connectionId,
      })),
    ),
  );
}

function recordMeetup({ meetupId, connectionId, status, actorId, recipientId }) {
  return safely('meetup', () =>
    insert([
      {
        userId: recipientId,
        type: 'MEETUP',
        actorId,
        connectionId,
        meetupId,
        meetupStatus: status,
      },
    ]),
  );
}

function recordCheckin({ meetupId, connectionId, userIds }) {
  return safely('checkin', () =>
    insert(
      userIds.map((userId) => ({
        userId,
        type: 'SAFETY_CHECKIN',
        actorId: userIds.find((id) => id !== userId),
        connectionId,
        meetupId,
      })),
    ),
  );
}

/** A moderator cancelled these bookings (`[{ userId, bookingId }]`). */
function recordBookingsCancelled(bookings) {
  if (bookings.length === 0) return Promise.resolve();
  return safely('booking cancelled', () =>
    insert(
      bookings.map((b) => ({
        userId: b.userId,
        type: 'BOOKING_CANCELLED',
        bookingId: b.bookingId,
      })),
    ),
  );
}

/** Reading a chat also reads its "new message" notification. */
function markChatRead(userId, connectionId) {
  return safely('chat read', () =>
    pool.query(
      `UPDATE notifications SET read_at = CURRENT_TIMESTAMP(3)
       WHERE user_id = ? AND type = 'CHAT_MESSAGE' AND connection_id = ? AND read_at IS NULL`,
      [userId, connectionId],
    ),
  );
}

// Rows about an ended connection (unmatched, blocked) are not shown.
const VISIBLE = `n.user_id = ? AND (n.connection_id IS NULL OR c.status = 'ACTIVE')`;

function toDto(row) {
  const { title, body } = textFor({
    type: row.type,
    name: row.actor_name || undefined,
    count: row.count,
    meetupStatus: row.meetup_status,
    refundedNpr: Number(row.refunded_npr ?? 0),
  });
  return {
    id: row.id,
    type: row.type,
    title,
    body,
    count: row.count,
    connectionId: row.connection_id,
    meetupId: row.meetup_id,
    meetupStatus: row.meetup_status,
    bookingId: row.booking_id,
    actor: row.actor_id ? { userId: row.actor_id, displayName: row.actor_name } : null,
    read: row.read_at !== null,
    readAt: row.read_at,
    createdAt: row.created_at,
  };
}

async function unreadCount(userId) {
  const [rows] = await pool.query(
    `SELECT COUNT(*) AS n FROM notifications n
     LEFT JOIN connections c ON c.id = n.connection_id
     WHERE ${VISIBLE} AND n.read_at IS NULL`,
    [userId],
  );
  return rows[0].n;
}

/** The newest 50, newest first, with the unread count. */
async function list(userId) {
  const [rows] = await pool.query(
    `SELECT n.id, n.type, n.actor_id, n.connection_id, n.meetup_id, n.meetup_status, n.booking_id,
            n.count, n.read_at, n.created_at, p.display_name AS actor_name,
            (SELECT SUM(w.amount_npr) FROM wallet_transactions w
             WHERE w.type = 'REFUND' AND n.booking_id IS NOT NULL
               AND w.booking_id = n.booking_id) AS refunded_npr
     FROM notifications n
     LEFT JOIN connections c ON c.id = n.connection_id
     LEFT JOIN profiles p ON p.user_id = n.actor_id
     WHERE ${VISIBLE}
     ORDER BY n.created_at DESC, n.id DESC
     LIMIT ${LIST_LIMIT}`,
    [userId],
  );
  return { notifications: rows.map(toDto), unreadCount: await unreadCount(userId) };
}

async function markRead(userId, id) {
  const [result] = await pool.query(
    `UPDATE notifications SET read_at = COALESCE(read_at, CURRENT_TIMESTAMP(3))
     WHERE id = ? AND user_id = ?`,
    [id, userId],
  );
  if (result.affectedRows === 0) {
    throw ApiError.notFound('Notification not found', 'NOTIFICATION_NOT_FOUND');
  }
  return { id, read: true, unreadCount: await unreadCount(userId) };
}

async function markAllRead(userId) {
  const [result] = await pool.query(
    'UPDATE notifications SET read_at = CURRENT_TIMESTAMP(3) WHERE user_id = ? AND read_at IS NULL',
    [userId],
  );
  return { updated: result.affectedRows, unreadCount: 0 };
}

/** For "export my data". */
async function forExport(userId) {
  const [rows] = await pool.query(
    `SELECT type, connection_id, meetup_id, meetup_status, booking_id, count, read_at, created_at
     FROM notifications WHERE user_id = ? ORDER BY id`,
    [userId],
  );
  return rows.map((r) => ({
    type: r.type,
    connectionId: r.connection_id,
    meetupId: r.meetup_id,
    meetupStatus: r.meetup_status,
    bookingId: r.booking_id,
    count: r.count,
    readAt: r.read_at,
    createdAt: r.created_at,
  }));
}

module.exports = {
  LIST_LIMIT,
  recordMessage,
  recordConnection,
  recordMeetup,
  recordCheckin,
  recordBookingsCancelled,
  markChatRead,
  list,
  markRead,
  markAllRead,
  forExport,
};
