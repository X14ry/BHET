'use strict';

const { pool } = require('../../config/db');

/**
 * A token identifies one app install. If it was registered by another account
 * (someone logged out and a different person logged in on the same phone),
 * it moves to the current user so the previous one stops receiving pushes.
 */
async function upsertDeviceToken({ userId, fcmToken, platform }, db = pool) {
  await db.query(
    `INSERT INTO device_tokens (user_id, fcm_token, platform) VALUES (?, ?, ?) AS new_row
     ON DUPLICATE KEY UPDATE user_id = new_row.user_id, platform = new_row.platform,
       updated_at = CURRENT_TIMESTAMP(3)`,
    [userId, fcmToken, platform],
  );
}

async function deleteDeviceToken(userId, fcmToken, db = pool) {
  await db.query('DELETE FROM device_tokens WHERE user_id = ? AND fcm_token = ?', [
    userId,
    fcmToken,
  ]);
}

async function deleteAllDeviceTokens(userId, db = pool) {
  await db.query('DELETE FROM device_tokens WHERE user_id = ?', [userId]);
}

module.exports = { upsertDeviceToken, deleteDeviceToken, deleteAllDeviceTokens };
