'use strict';

/**
 * Mounts every feature module under /api/v1.
 * The full route list is generated into docs/API.md (`npm run docs:routes`),
 * and tests/apiDocs.test.js fails if the docs or Postman drift from this file.
 */
const express = require('express');
const { requireAuth } = require('./middleware/auth');
const requireAdmin = require('./middleware/requireAdmin');
const healthRoutes = require('./modules/health/routes');
const authRoutes = require('./modules/auth/routes');
const metaRoutes = require('./modules/meta/routes');
const usersRoutes = require('./modules/users/routes');
const profileRoutes = require('./modules/profiles/routes');
const preferencesRoutes = require('./modules/preferences/routes');
const deviceTokenRoutes = require('./modules/notifications/routes');
const trustedContactRoutes = require('./modules/trustedContacts/routes');
const discoveryRoutes = require('./modules/discovery/routes');
const interactionRoutes = require('./modules/interactions/routes');
const connectionRoutes = require('./modules/connections/routes');
const chatRoutes = require('./modules/chat/routes');
const venueRoutes = require('./modules/venues/routes');
const { connectionMeetups, meetups } = require('./modules/meetups/routes');
const safetyRoutes = require('./modules/safety/routes');
const adminRoutes = require('./modules/admin/routes');

const router = express.Router();

router.use('/health', healthRoutes);
router.use('/auth', authRoutes);
router.use('/meta', metaRoutes);

/** Everything under /me belongs to the signed-in user; requireAuth runs once per request. */
const me = express.Router();
me.use(requireAuth);
me.use('/preferences', preferencesRoutes);
me.use('/device-token', deviceTokenRoutes);
me.use('/trusted-contacts', trustedContactRoutes);
me.use('/', usersRoutes);
me.use('/', profileRoutes);
router.use('/me', me);

router.use('/discovery', requireAuth, discoveryRoutes);
router.use('/interactions', requireAuth, interactionRoutes);
router.use('/connections', requireAuth, chatRoutes, connectionMeetups, connectionRoutes);
router.use('/venues', requireAuth, venueRoutes);
router.use('/meetups', requireAuth, meetups);
router.use('/safety', requireAuth, safetyRoutes);
router.use('/admin', requireAuth, requireAdmin, adminRoutes);

module.exports = router;
