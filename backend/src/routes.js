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
const verificationRoutes = require('./modules/verification/routes');
const notificationFeedRoutes = require('./modules/notifications/feedRoutes');
const { activities, myBookings, myAvailability } = require('./modules/activities/routes');
const { myPayments, myWallet, esewaReturn } = require('./modules/payments/routes');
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
// eSewa sends the payer's browser here, without our session: see payments/esewa.js.
router.use('/payments/esewa', esewaReturn);

/** Everything under /me belongs to the signed-in user; requireAuth runs once per request. */
const me = express.Router();
me.use(requireAuth);
me.use('/preferences', preferencesRoutes);
me.use('/device-token', deviceTokenRoutes);
me.use('/trusted-contacts', trustedContactRoutes);
me.use('/verification', verificationRoutes);
me.use('/notifications', notificationFeedRoutes);
me.use('/bookings', myBookings);
me.use('/availability', myAvailability);
me.use('/payments', myPayments);
me.use('/wallet', myWallet);
me.use('/', usersRoutes);
me.use('/', profileRoutes);
router.use('/me', me);

router.use('/discovery', requireAuth, discoveryRoutes);
router.use('/interactions', requireAuth, interactionRoutes);
router.use('/connections', requireAuth, chatRoutes, connectionMeetups, connectionRoutes);
router.use('/venues', requireAuth, venueRoutes);
router.use('/activities', requireAuth, activities);
router.use('/meetups', requireAuth, meetups);
router.use('/safety', requireAuth, safetyRoutes);
router.use('/admin', requireAuth, requireAdmin, adminRoutes);

module.exports = router;
