'use strict';

const { z } = require('zod');

const connectionParams = z.object({
  id: z.coerce
    .number({ error: 'Connection id must be a number' })
    .int({ error: 'Connection id must be a whole number' })
    .positive({ error: 'Connection id must be positive' }),
});

module.exports = { connectionParams };
