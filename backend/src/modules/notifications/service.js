'use strict';

/** Push device registration. Sending notifications (FCM) arrives in Phase 5. */
const repo = require('./repo');

async function registerDeviceToken(userId, { fcmToken, platform }) {
  await repo.upsertDeviceToken({ userId, fcmToken, platform });
}

async function removeDeviceToken(userId, { fcmToken }) {
  if (fcmToken) await repo.deleteDeviceToken(userId, fcmToken);
  else await repo.deleteAllDeviceTokens(userId);
}

module.exports = { registerDeviceToken, removeDeviceToken };
