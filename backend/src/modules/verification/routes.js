'use strict';

/** Mounted at /api/v1/me/verification (behind requireAuth). Demo only: see service.js. */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/', asyncHandler(controller.get));
router.post(
  '/steps/:step',
  validate({ params: schema.stepParams }),
  asyncHandler(controller.completeStep),
);
router.post('/submit', asyncHandler(controller.submit));

module.exports = router;
