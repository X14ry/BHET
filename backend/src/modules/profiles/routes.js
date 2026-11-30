'use strict';

/** Mounted at /api/v1/me (behind requireAuth). */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const { uploadPhoto } = require('../../middleware/upload');
const schema = require('./schema');
const controller = require('./controller');

const router = express.Router();

router.get('/', asyncHandler(controller.getMe));

router.put(
  '/profile',
  validate({ body: schema.updateProfile }),
  asyncHandler(controller.updateProfile),
);

router.put(
  '/interests',
  validate({ body: schema.setInterests }),
  asyncHandler(controller.setInterests),
);

router.post('/photos', uploadPhoto, asyncHandler(controller.addPhoto));

// Registered before "/photos/:id" so "order" is never read as an id.
router.put(
  '/photos/order',
  validate({ body: schema.photoOrder }),
  asyncHandler(controller.reorderPhotos),
);

router.delete(
  '/photos/:id',
  validate({ params: schema.photoParams }),
  asyncHandler(controller.deletePhoto),
);

module.exports = router;
