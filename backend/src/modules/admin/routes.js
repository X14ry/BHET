'use strict';

/** /api/v1/admin/* (behind requireAuth + requireAdmin). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');
const verificationSchema = require('../verification/schema');
const devTools = require('./devTools');

const router = express.Router();

router.get('/summary', asyncHandler(controller.summary));
router.get('/revenue', validate({ query: schema.revenue }), asyncHandler(controller.revenue));
router.get(
  '/payments',
  validate({ query: schema.listPayments }),
  asyncHandler(controller.listPayments),
);
router.get(
  '/activities',
  validate({ query: schema.listActivities }),
  asyncHandler(controller.listActivities),
);
router.post(
  '/activities',
  validate({ body: schema.createActivity }),
  asyncHandler(controller.createActivity),
);
router.get(
  '/activities/:id',
  validate({ params: schema.idParams }),
  asyncHandler(controller.getActivity),
);
router.patch(
  '/activities/:id',
  validate({ params: schema.idParams, body: schema.updateActivity }),
  asyncHandler(controller.updateActivity),
);
router.delete(
  '/activities/:id',
  validate({ params: schema.idParams }),
  asyncHandler(controller.deleteActivity),
);
router.get(
  '/activities/:id/sessions',
  validate({ params: schema.idParams }),
  asyncHandler(controller.listSessions),
);
router.get(
  '/activities/:id/bookings',
  validate({ params: schema.idParams, query: schema.sessionQuery }),
  asyncHandler(controller.sessionBookings),
);
router.post(
  '/activities/:id/sessions/cancel',
  validate({ params: schema.idParams, body: schema.cancelSession }),
  asyncHandler(controller.cancelSession),
);
router.post(
  '/activities/:id/sessions/reopen',
  validate({ params: schema.idParams, body: schema.reopenSession }),
  asyncHandler(controller.reopenSession),
);
router.post(
  '/bookings/:id/cancel',
  validate({ params: schema.idParams, body: schema.cancelBooking }),
  asyncHandler(controller.cancelBooking),
);

// Developer tools: not in production, where they answer 404 like any unknown route.
const dev = express.Router();
dev.use((req, res, next) => next(devTools.enabled() ? undefined : 'router'));
dev.get('/status', asyncHandler(controller.devStatus));
dev.post(
  '/activities/:id/demo-bookings',
  validate({ params: schema.idParams, body: schema.demoBookings }),
  asyncHandler(controller.devDemoBookings),
);
dev.post(
  '/wallet-credit',
  validate({ body: schema.walletCredit }),
  asyncHandler(controller.devWalletCredit),
);
dev.delete('/demo-attendees', asyncHandler(controller.devRemoveDemoAttendees));
router.use('/dev', dev);

router.get('/users', validate({ query: schema.listUsers }), asyncHandler(controller.listUsers));
router.get(
  '/verifications',
  validate({ query: schema.listVerifications }),
  asyncHandler(controller.listVerifications),
);
router.get(
  '/reports',
  validate({ query: schema.listReports }),
  asyncHandler(controller.listReports),
);
router.patch(
  '/reports/:id',
  validate({ params: schema.idParams, body: schema.updateReport }),
  asyncHandler(controller.updateReport),
);
router.post(
  '/users/:id/suspend',
  validate({ params: schema.idParams }),
  asyncHandler(controller.suspend),
);
router.post(
  '/users/:id/unsuspend',
  validate({ params: schema.idParams }),
  asyncHandler(controller.unsuspend),
);
router.patch(
  '/users/:id/verification',
  validate({ params: schema.idParams, body: verificationSchema.review }),
  asyncHandler(controller.reviewVerification),
);

module.exports = router;
