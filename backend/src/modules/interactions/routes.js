'use strict';

/** /api/v1/interactions (behind requireAuth). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.post('/', validate({ body: schema.createInteraction }), asyncHandler(controller.create));

module.exports = router;
