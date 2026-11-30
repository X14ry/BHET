'use strict';

const { z } = require('zod');

const INTERACTION_TYPES = Object.freeze(['LIKE', 'PASS', 'HIDE']);

const createInteraction = z.strictObject({
  toUserId: z
    .number({ error: 'toUserId must be a number' })
    .int({ error: 'toUserId must be a whole number' })
    .positive({ error: 'toUserId must be positive' }),
  type: z.enum(INTERACTION_TYPES, { error: 'type must be LIKE, PASS or HIDE' }),
});

module.exports = { INTERACTION_TYPES, createInteraction };
