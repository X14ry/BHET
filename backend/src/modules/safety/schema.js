'use strict';

const { z } = require('zod');
const { cleanText, codePointLength } = require('../../utils/text');

/** Must match the reports.reason ENUM and the report_reasons seed. */
const REPORT_REASONS = Object.freeze([
  'HARASSMENT',
  'UNSOLICITED_EXPLICIT',
  'FAKE_PROFILE',
  'LOCATION_PRESSURE',
  'UNDERAGE',
  'SCAM_SPAM',
  'OTHER',
]);
const DETAILS_MAX_LENGTH = 1000;

const positiveId = (label) =>
  z
    .number({ error: `${label} must be a number` })
    .int({ error: `${label} must be a whole number` })
    .positive({ error: `${label} must be positive` });

const block = z.strictObject({ userId: positiveId('userId') });

const userParams = z.object({
  userId: z.coerce.number({ error: 'userId must be a number' }).pipe(positiveId('userId')),
});

const details = z
  .union([z.string({ error: 'details must be text' }), z.null()])
  .transform((value) => {
    if (value === null) return null;
    const cleaned = cleanText(value);
    return cleaned === '' ? null : cleaned;
  })
  .pipe(
    z.union([
      z.null(),
      z.string().refine((value) => codePointLength(value) <= DETAILS_MAX_LENGTH, {
        error: `details must be at most ${DETAILS_MAX_LENGTH} characters`,
      }),
    ]),
  );

const report = z.strictObject({
  userId: positiveId('userId'),
  connectionId: positiveId('connectionId').optional(),
  reason: z.enum(REPORT_REASONS, { error: 'Choose a reason from GET /meta/report-reasons' }),
  details: details.optional(),
  // The report form's "Also block this person" switch.
  alsoBlock: z.boolean({ error: 'alsoBlock must be true or false' }).optional(),
});

module.exports = { REPORT_REASONS, block, userParams, report };
