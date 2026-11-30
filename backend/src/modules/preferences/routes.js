'use strict';

/** Mounted at /api/v1/me/preferences (behind requireAuth). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/', asyncHandler(controller.getPreferences));
router.put(
  '/',
  validate({ body: schema.updatePreferences }),
  asyncHandler(controller.updatePreferences),
);

module.exports = router;
