'use strict';

/** /api/v1/safety/* (behind requireAuth). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.post('/block', validate({ body: schema.block }), asyncHandler(controller.block));
router.delete(
  '/block/:userId',
  validate({ params: schema.userParams }),
  asyncHandler(controller.unblock),
);
router.get('/blocks', asyncHandler(controller.listBlocks));
router.post('/report', validate({ body: schema.report }), asyncHandler(controller.report));

module.exports = router;
