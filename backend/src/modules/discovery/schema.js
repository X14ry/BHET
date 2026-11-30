'use strict';

const { z } = require('zod');

const discoveryQuery = z.object({
  limit: z.coerce
    .number({ error: 'limit must be a number' })
    .int({ error: 'limit must be a whole number' })
    .min(1, { error: 'limit must be between 1 and 20' })
    .max(20, { error: 'limit must be between 1 and 20' })
    .default(10),
  cursor: z.string().max(200, { error: 'Invalid cursor' }).optional(),
});

module.exports = { discoveryQuery };
