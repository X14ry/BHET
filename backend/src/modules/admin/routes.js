'use strict';

/** /api/v1/admin/* (behind requireAuth + requireAdmin). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');
const verificationSchema = require('../verification/schema');

const router = express.Router();

router.get('/summary', asyncHandler(controller.summary));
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
