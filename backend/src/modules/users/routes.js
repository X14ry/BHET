'use strict';

/** Mounted at /api/v1/me (behind requireAuth): GET /me/export, DELETE /me. */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const { passwordConfirmLimiter } = require('../../middleware/rateLimit');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/export', asyncHandler(controller.exportData));
router.delete(
  '/',
  passwordConfirmLimiter,
  validate({ body: schema.deleteAccount }),
  asyncHandler(controller.deleteAccount),
);

module.exports = router;
