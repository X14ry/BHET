'use strict';

const { z } = require('zod');

const icebreakersQuery = z.object({
  count: z.coerce
    .number({ error: 'count must be a number' })
    .int({ error: 'count must be a whole number' })
    .min(1, { error: 'count must be between 1 and 10' })
    .max(10, { error: 'count must be between 1 and 10' })
    .default(3),
});

module.exports = { icebreakersQuery };
