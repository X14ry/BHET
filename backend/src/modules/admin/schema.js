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

const USER_STATUSES = Object.freeze(['ACTIVE', 'SUSPENDED']);

/** GET /admin/users: `q` matches the email, the display name or an exact user id. */
const listUsers = z.strictObject({
  q: z.string().trim().max(254, { error: 'q must be at most 254 characters' }).optional(),
  status: z
    .enum(USER_STATUSES, { error: `status must be one of ${USER_STATUSES.join(', ')}` })
    .optional(),
  limit: positiveInt('limit').max(100, { error: 'limit must be at most 100' }).default(50),
  before: positiveInt('before').optional(),
});

const VERIFICATION_STATUSES = Object.freeze(['PENDING', 'VERIFIED', 'REJECTED']);

/** GET /admin/verifications: the review queue (PENDING by default). */
const listVerifications = z.strictObject({
  status: z
    .enum(VERIFICATION_STATUSES, {
      error: `status must be one of ${VERIFICATION_STATUSES.join(', ')}`,
    })
    .default('PENDING'),
  limit: positiveInt('limit').max(100, { error: 'limit must be at most 100' }).default(50),
});

const updateReport = z.strictObject({
  status: z.enum(REPORT_STATUSES, { error: `status must be one of ${REPORT_STATUSES.join(', ')}` }),
});

module.exports = {
  REPORT_STATUSES,
  USER_STATUSES,
  VERIFICATION_STATUSES,
  listReports,
  listUsers,
  listVerifications,
  idParams,
  updateReport,
};
