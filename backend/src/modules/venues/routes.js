'use strict';

/** /api/v1/venues (behind requireAuth). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/', validate({ query: schema.listQuery }), asyncHandler(controller.list));

module.exports = router;
