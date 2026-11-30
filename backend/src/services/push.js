'use strict';

/**
 * Push notifications via Firebase Cloud Messaging, behind FCM_ENABLED.
 *
 * With FCM_ENABLED=false (the default) nothing is sent and nothing from
 * Firebase is loaded. The app still works: real-time events arrive over
 * Socket.IO and the app shows local notifications itself.
 *
 * Sending never throws to the caller: failures are logged and the request
 * that triggered the push still succeeds. Tokens FCM reports as invalid are
 * deleted, so dead installs stop being retried.
 */
const { env } = require('../config/env');
const { pool } = require('../config/db');
const logger = require('../config/logger');

const MAX_TOKENS_PER_REQUEST = 500; // FCM multicast limit
const INVALID_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
  'messaging/invalid-argument',
]);

function firebaseTransport() {
  const { getMessaging } = require('firebase-admin/messaging');
  const { getFirebaseApp } = require('../config/firebase');
  return { send: (message) => getMessaging(getFirebaseApp()).sendEachForMulticast(message) };
}

let transport = env.FCM_ENABLED ? firebaseTransport() : null;

/** Tests swap in a fake transport ({ send(message) -> { responses } }); null switches push off. */
function setTransport(fake) {
  transport = fake;
}

function isEnabled() {
  return transport !== null;
}

/** FCM data values must be strings. */
function stringifyData(data) {
  return Object.fromEntries(Object.entries(data).map(([key, value]) => [key, String(value)]));
}

/**
 * Sends `{ title, body, data }` to every registered device of `userIds`.
 * Returns { sent, failed, removed } (all 0 when push is off).
 */
async function sendToUsers(userIds, { title, body, data = {} }) {
  const result = { sent: 0, failed: 0, removed: 0 };
  if (!transport || userIds.length === 0) return result;
  try {
    const [rows] = await pool.query(
      'SELECT id, fcm_token FROM device_tokens WHERE user_id IN (?)',
      [userIds],
    );
    for (let i = 0; i < rows.length; i += MAX_TOKENS_PER_REQUEST) {
      const batch = rows.slice(i, i + MAX_TOKENS_PER_REQUEST);
      const response = await transport.send({
        tokens: batch.map((row) => row.fcm_token),
        notification: { title, body },
        data: stringifyData(data),
        android: { priority: 'high' },
      });
      const invalid = [];
      response.responses.forEach((item, index) => {
        if (item.success) result.sent += 1;
        else {
          result.failed += 1;
          if (INVALID_TOKEN_CODES.has(item.error?.code)) invalid.push(batch[index].id);
        }
      });
      if (invalid.length > 0) {
        await pool.query('DELETE FROM device_tokens WHERE id IN (?)', [invalid]);
        result.removed += invalid.length;
      }
    }
  } catch (err) {
    logger.error({ err: { message: err.message, code: err.code } }, 'Push notification failed');
  }
  return result;
}

module.exports = { sendToUsers, setTransport, isEnabled, INVALID_TOKEN_CODES };
