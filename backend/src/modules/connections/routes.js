'use strict';

/** /api/v1/connections (behind requireAuth). Chat routes join in Phase 4. */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/', asyncHandler(controller.list));
router.get('/:id', validate({ params: schema.connectionParams }), asyncHandler(controller.get));
router.delete(
  '/:id',
  validate({ params: schema.connectionParams }),
  asyncHandler(controller.unmatch),
);

module.exports = router;
