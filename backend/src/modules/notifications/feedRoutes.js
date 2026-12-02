'use strict';

/** Mounted at /api/v1/me/notifications (behind requireAuth). */
const express = require('express');
const { z } = require('zod');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const feed = require('./feed');

const idParams = z.object({
  id: z.coerce
    .number({ error: 'id must be a number' })
    .int({ error: 'id must be a whole number' })
    .positive({ error: 'id must be positive' }),
});

const router = express.Router();

router.get(
  '/',
  asyncHandler(async (req, res) => {
    const { notifications, unreadCount } = await feed.list(req.user.id);
    res.set('Cache-Control', 'no-store');
    res.json({ data: notifications, meta: { unreadCount } });
  }),
);
router.post(
  '/read-all',
  asyncHandler(async (req, res) => {
    res.json({ data: await feed.markAllRead(req.user.id) });
  }),
);
router.patch(
  '/:id/read',
  validate({ params: idParams }),
  asyncHandler(async (req, res) => {
    res.json({ data: await feed.markRead(req.user.id, req.params.id) });
  }),
);

module.exports = router;
