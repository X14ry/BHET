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
      title: 'New message',
      body: `${await displayName(senderId)} sent you a message`,
      data: { type: 'CHAT_MESSAGE', connectionId },
    });
  });
}

function newConnection({ connectionId, userIds }) {
  return background('newConnection', async () => {
    for (const userId of userIds) {
      const other = userIds.find((id) => id !== userId);
      await push.sendToUsers([userId], {
        title: "It's mutual!",
        body: `You and ${await displayName(other)} are now connected`,
        data: { type: 'NEW_CONNECTION', connectionId },
      });
    }
  });
}

const MEETUP_TEXT = {
  PROPOSED: 'proposed a meetup',
  ACCEPTED: 'accepted your meetup plan',
  DECLINED: 'declined the meetup plan',
  CANCELLED: 'cancelled the meetup plan',
  COMPLETED: 'marked the meetup as completed',
};

function meetupUpdate({ meetupId, connectionId, status, actorId, recipientId }) {
  return background('meetupUpdate', async () => {
    await push.sendToUsers([recipientId], {
      title: 'Meetup plan',
      body: `${await displayName(actorId)} ${MEETUP_TEXT[status]}`,
      data: { type: 'MEETUP', meetupId, connectionId, status },
    });
  });
}

function safetyCheckin({ meetupId, userIds }) {
  return background('safetyCheckin', async () => {
    await push.sendToUsers(userIds, {
      title: 'Are you safe?',
      body: 'How did your meetup go? Tap to mark it completed or get help.',
      data: { type: 'SAFETY_CHECKIN', meetupId },
    });
  });
}

module.exports = { newMessage, newConnection, meetupUpdate, safetyCheckin };
