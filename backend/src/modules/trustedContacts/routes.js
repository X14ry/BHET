'use strict';

/** Mounted at /api/v1/me/trusted-contacts (behind requireAuth). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/', asyncHandler(controller.list));
router.post('/', validate({ body: schema.create }), asyncHandler(controller.create));
router.delete('/:id', validate({ params: schema.idParams }), asyncHandler(controller.remove));

module.exports = router;
