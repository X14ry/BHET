'use strict';

/**
 * Two routers (both behind requireAuth):
 *   connectionMeetups  mounted at /api/v1/connections   (/:id/meetups)
 *   meetups            mounted at /api/v1/meetups
 */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const controller = require('./controller');

const connectionMeetups = express.Router();
connectionMeetups.post(
  '/:id/meetups',
  validate({ params: schema.idParams, body: schema.propose }),
  asyncHandler(controller.propose),
);
connectionMeetups.get(
  '/:id/meetups',
  validate({ params: schema.idParams }),
  asyncHandler(controller.listForConnection),
);

const meetups = express.Router();
meetups.get('/', validate({ query: schema.listMine }), asyncHandler(controller.listMine));
meetups.get('/:id', validate({ params: schema.idParams }), asyncHandler(controller.get));
meetups.patch(
  '/:id',
  validate({ params: schema.idParams, body: schema.act }),
  asyncHandler(controller.act),
);
meetups.get(
  '/:id/share-text',
  validate({ params: schema.idParams }),
  asyncHandler(controller.shareText),
);

module.exports = { connectionMeetups, meetups };
