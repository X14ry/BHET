'use strict';

const { z } = require('zod');

const fcmToken = z
  .string({ error: 'fcmToken is required' })
  .trim()
  .min(1, { error: 'fcmToken is required' })
  .max(512, { error: 'fcmToken is too long' })
  .regex(/^[\x21-\x7e]+$/, { error: 'fcmToken contains invalid characters' });

const registerDeviceToken = z.object({
  fcmToken,
  platform: z.enum(['ANDROID', 'IOS', 'WEB'], { error: 'platform must be ANDROID, IOS or WEB' }),
});

/** Without a body, every token of the user is removed (e.g. "log out everywhere"). */
const removeDeviceToken = z.object({ fcmToken: fcmToken.optional() });

module.exports = { registerDeviceToken, removeDeviceToken };
