'use strict';

const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const controller = require('./controller');

const router = express.Router();

router.get('/', asyncHandler(controller.getHealth));

module.exports = router;
