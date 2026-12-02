'use strict';

const { z } = require('zod');
const { STEPS, REVIEW_STATUSES } = require('./service');

const stepParams = z.object({
  step: z.enum(STEPS, { error: `step must be one of ${STEPS.join(', ')}` }),
});

const review = z.strictObject({
  status: z.enum(REVIEW_STATUSES, {
    error: `status must be one of ${REVIEW_STATUSES.join(', ')}`,
  }),
});

module.exports = { stepParams, review };
