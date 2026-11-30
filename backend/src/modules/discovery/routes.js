'use strict';

/** /api/v1/discovery (behind requireAuth). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/', validate({ query: schema.discoveryQuery }), asyncHandler(controller.discover));

module.exports = router;
