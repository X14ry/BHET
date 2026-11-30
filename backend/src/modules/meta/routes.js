'use strict';

/** /api/v1/meta/*: public catalogs, no auth. */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/interests', asyncHandler(controller.interests));
router.get('/areas', asyncHandler(controller.areas));
router.get('/report-reasons', asyncHandler(controller.reportReasons));
router.get('/genders', asyncHandler(controller.genders));
router.get(
  '/icebreakers/random',
  validate({ query: schema.icebreakersQuery }),
  asyncHandler(controller.randomIcebreakers),
);

module.exports = router;
