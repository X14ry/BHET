'use strict';

/** Mounted at /api/v1/me/device-token (behind requireAuth). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.post(
  '/',
  validate({ body: schema.registerDeviceToken }),
  asyncHandler(controller.registerDeviceToken),
);
router.delete(
  '/',
  validate({ body: schema.removeDeviceToken }),
  asyncHandler(controller.removeDeviceToken),
);

module.exports = router;
