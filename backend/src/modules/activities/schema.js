'use strict';

const { z } = require('zod');
const { cleanText } = require('../../utils/text');
const { nepalDate, addDays } = require('../../utils/nepalTime');
const { CATEGORIES } = require('./service');
const { PARTS, MAX_DAYS_AHEAD } = require('./availability');

const positiveId = (label) =>
  z.coerce
    .number({ error: `${label} must be a number` })
    .int({ error: `${label} must be a whole number` })
    .positive({ error: `${label} must be positive` });

const idParams = z.object({ id: positiveId('id') });

const listQuery = z.strictObject({
  category: z
    .enum(CATEGORIES, { error: `category must be one of ${CATEGORIES.join(', ')}` })
    .optional(),
  fitsMyTime: z
    .enum(['true', 'false'], { error: 'fitsMyTime must be true or false' })
    .transform((v) => v === 'true')
    .optional(),
});

const text = (label, max) =>
  z
    .string({ error: `${label} must be text` })
    .transform((v) => cleanText(v).trim())
    .pipe(z.string().max(max, { error: `${label} must be at most ${max} characters` }));

const createBooking = z.strictObject({
  startsAt: z.iso.datetime({ error: 'startsAt must be an ISO date-time', offset: true }),
  attendeeName: text('attendeeName', 60).pipe(
    z.string().min(1, { error: 'attendeeName is required' }),
  ),
  contactPhone: z
    .string({ error: 'contactPhone must be text' })
    .transform((v) => v.replace(/[\s().-]/g, ''))
    .pipe(z.string().regex(/^\+?\d{7,15}$/, { error: 'Enter a valid phone number' }))
    .optional(),
  notes: text('notes', 300).optional(),
  consent: z.literal(true, { error: 'Please agree to the activity guidelines' }),
  method: z.enum(['FREE', 'WALLET', 'ESEWA'], { error: 'method must be FREE, WALLET or ESEWA' }),
});

const slot = z.strictObject({
  date: z.iso.date({ error: 'date must be YYYY-MM-DD' }),
  part: z.enum(PARTS, { error: `part must be one of ${PARTS.join(', ')}` }),
});

const replaceAvailability = z
  .strictObject({
    slots: z
      .array(slot, { error: 'slots must be a list' })
      .max(MAX_DAYS_AHEAD * 3 + 3, { error: 'Too many slots' }),
  })
  .superRefine((value, ctx) => {
    const today = nepalDate(new Date());
    const last = addDays(today, MAX_DAYS_AHEAD);
    value.slots.forEach((s, i) => {
      if (s.date < today || s.date > last) {
        ctx.addIssue({
          code: 'custom',
          path: ['slots', i, 'date'],
          message: `Choose a day from today to ${MAX_DAYS_AHEAD} days ahead`,
        });
      }
    });
  });

module.exports = { idParams, listQuery, createBooking, replaceAvailability };
