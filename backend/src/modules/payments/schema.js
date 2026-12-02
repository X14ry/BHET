'use strict';

const { z } = require('zod');
const { TOP_UP_MIN_NPR, TOP_UP_MAX_NPR } = require('./service');

const idParams = z.object({
  id: z.coerce
    .number({ error: 'id must be a number' })
    .int({ error: 'id must be a whole number' })
    .positive({ error: 'id must be positive' }),
});

const topUp = z.strictObject({
  amountNpr: z
    .number({ error: 'amountNpr must be a number' })
    .int({ error: 'Top up a whole number of rupees' })
    .min(TOP_UP_MIN_NPR, { error: `Top up at least Rs ${TOP_UP_MIN_NPR}` })
    .max(TOP_UP_MAX_NPR, { error: `Top up at most Rs ${TOP_UP_MAX_NPR}` }),
});

const verify = z.strictObject({
  data: z.string().max(4000).optional(),
  outcome: z.enum(['success', 'failure']).optional(),
});

const successQuery = z.object({ data: z.string().min(1).max(4000) });

module.exports = { idParams, topUp, verify, successQuery };
