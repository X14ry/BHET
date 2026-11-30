'use strict';

const { z } = require('zod');

const VENUE_CATEGORIES = Object.freeze([
  'CAFE',
  'PARK',
  'RESTAURANT',
  'MUSEUM',
  'LIBRARY',
  'MALL',
  'OTHER',
]);

const listQuery = z.strictObject({
  areaId: z.coerce
    .number({ error: 'areaId must be a number' })
    .int({ error: 'areaId must be a whole number' })
    .positive({ error: 'areaId must be positive' })
    .optional(),
  category: z.enum(VENUE_CATEGORIES, { error: 'Unknown venue category' }).optional(),
  city: z.string().trim().min(1).max(80).optional(),
});

module.exports = { VENUE_CATEGORIES, listQuery };
