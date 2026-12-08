'use strict';

/**
 * What BHET pushes, and when. Called after a change is committed. Each
 * function runs in the background and returns a promise that never rejects
 * (an unhandled rejection would stop the server), so request handlers can
 * ignore it and tests can await it.
 *
 * Privacy: pushes never contain message text, exact times or places; lock
 * screens can be seen by others. The app fetches details after a tap, using
 * `data.type` and the ids.
 */
const { pool } = require('../../config/db');
const logger = require('../../config/logger');
const push = require('../../services/push');
const { textFor } = require('./texts');

function background(label, work) {
  if (!push.isEnabled()) return Promise.resolve();
  return work().catch((err) => {
    logger.error({ err: { message: err.message, code: err.code } }, `Push (${label}) failed`);
  });
}

async function displayName(userId) {
  const [rows] = await pool.query('SELECT display_name FROM profiles WHERE user_id = ?', [userId]);
  return rows[0]?.display_name || 'Someone';
}

function newMessage({ connectionId, senderId, recipientId }) {
  return background('newMessage', async () => {
    await push.sendToUsers([recipientId], {
      ...textFor({ type: 'CHAT_MESSAGE', name: await displayName(senderId) }),
      data: { type: 'CHAT_MESSAGE', connectionId },
    });
  });
}

function newConnection({ connectionId, userIds }) {
  return background('newConnection', async () => {
    for (const userId of userIds) {
      const other = userIds.find((id) => id !== userId);
      await push.sendToUsers([userId], {
        ...textFor({ type: 'NEW_CONNECTION', name: await displayName(other) }),
        data: { type: 'NEW_CONNECTION', connectionId },
      });
    }
  });
}

function meetupUpdate({ meetupId, connectionId, status, actorId, recipientId }) {
  return background('meetupUpdate', async () => {
    await push.sendToUsers([recipientId], {
      ...textFor({ type: 'MEETUP', name: await displayName(actorId), meetupStatus: status }),
      data: { type: 'MEETUP', meetupId, connectionId, status },
    });
  });
}

function safetyCheckin({ meetupId, userIds }) {
  return background('safetyCheckin', async () => {
    await push.sendToUsers(userIds, {
      ...textFor({ type: 'SAFETY_CHECKIN' }),
      data: { type: 'SAFETY_CHECKIN', meetupId },
    });
  });
}

/** A moderator cancelled these bookings: `[{ userId, bookingId, refundedNpr }]`. */
function bookingsCancelled(bookings) {
  return background('bookingsCancelled', async () => {
    for (const { userId, bookingId, refundedNpr } of bookings) {
      await push.sendToUsers([userId], {
        ...textFor({ type: 'BOOKING_CANCELLED', refundedNpr }),
        data: { type: 'BOOKING_CANCELLED', bookingId },
      });
    }
  });
}

module.exports = { newMessage, newConnection, meetupUpdate, safetyCheckin, bookingsCancelled };
