'use strict';

/**
 * /api/v1/connections/:id/messages and /:id/read (behind requireAuth).
 * REST is the fallback; the app sends over Socket.IO when connected.
 */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const { messageLimiter } = require('../../middleware/rateLimit');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get(
  '/:id/messages',
  validate({ params: schema.connectionParams, query: schema.listQuery }),
  asyncHandler(controller.list),
);
router.post(
  '/:id/messages',
  messageLimiter,
  validate({ params: schema.connectionParams, body: schema.sendBody }),
  asyncHandler(controller.send),
);
router.post(
  '/:id/read',
  validate({ params: schema.connectionParams, body: schema.readBody }),
  asyncHandler(controller.read),
);

module.exports = router;
