'use strict';

const { z } = require('zod');

const REPORT_STATUSES = Object.freeze(['OPEN', 'REVIEWING', 'ACTIONED', 'DISMISSED']);

const positiveInt = (label) =>
  z.coerce
    .number({ error: `${label} must be a number` })
    .int({ error: `${label} must be a whole number` })
    .positive({ error: `${label} must be positive` });

const listReports = z.strictObject({
  status: z
    .enum(REPORT_STATUSES, { error: `status must be one of ${REPORT_STATUSES.join(', ')}` })
    .optional(),
  limit: positiveInt('limit').max(100, { error: 'limit must be at most 100' }).default(50),
  before: positiveInt('before').optional(),
});

const idParams = z.object({ id: positiveInt('id') });

const updateReport = z.strictObject({
  status: z.enum(REPORT_STATUSES, { error: `status must be one of ${REPORT_STATUSES.join(', ')}` }),
});

module.exports = { REPORT_STATUSES, listReports, idParams, updateReport };
