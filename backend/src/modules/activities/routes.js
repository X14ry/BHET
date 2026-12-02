'use strict';

/**
 * /api/v1/activities (auth), /api/v1/me/bookings and /api/v1/me/availability.
 */
const express = require('express');
const asyncHandler = require('../../utils/asyncHandler');
const validate = require('../../middleware/validate');
const schema = require('./schema');
const service = require('./service');
const bookings = require('./bookings');
const availability = require('./availability');

const activities = express.Router();
activities.get(
  '/',
  validate({ query: schema.listQuery }),
  asyncHandler(async (req, res) => {
    res.json({ data: await service.list(req.user.id, req.query) });
  }),
);
activities.get(
  '/:id',
  validate({ params: schema.idParams }),
  asyncHandler(async (req, res) => {
    res.json({ data: await service.get(req.user.id, req.params.id) });
  }),
);
activities.post(
  '/:id/bookings',
  validate({ params: schema.idParams, body: schema.createBooking }),
  asyncHandler(async (req, res) => {
    res.status(201).json({ data: await bookings.create(req.user.id, req.params.id, req.body) });
  }),
);

const myBookings = express.Router();
myBookings.get(
  '/',
  asyncHandler(async (req, res) => {
    res.json({ data: await bookings.list(req.user.id) });
  }),
);
myBookings.get(
  '/:id',
  validate({ params: schema.idParams }),
  asyncHandler(async (req, res) => {
    res.json({ data: await bookings.get(req.user.id, req.params.id) });
  }),
);
myBookings.post(
  '/:id/cancel',
  validate({ params: schema.idParams }),
  asyncHandler(async (req, res) => {
    res.json({ data: await bookings.cancel(req.user.id, req.params.id) });
  }),
);

const myAvailability = express.Router();
myAvailability.get(
  '/',
  asyncHandler(async (req, res) => {
    res.json({ data: await availability.get(req.user.id) });
  }),
);
myAvailability.put(
  '/',
  validate({ body: schema.replaceAvailability }),
  asyncHandler(async (req, res) => {
    res.json({ data: await availability.replace(req.user.id, req.body.slots) });
  }),
);

module.exports = { activities, myBookings, myAvailability };
