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

/** An optional { from, to } range of ISO date-times (to is exclusive). */
const isoTime = (label) =>
  z.iso
    .datetime({ error: `${label} must be an ISO date-time`, offset: true })
    .transform((value) => new Date(value))
    .optional();

const dateRange = {
  from: isoTime('from'),
  to: isoTime('to'),
};

const fromBeforeTo = (range) => !range.from || !range.to || range.from < range.to;
const rangeOrder = { error: 'from must be before to', path: ['to'] };

/** GET /admin/revenue */
const revenue = z.strictObject(dateRange).refine(fromBeforeTo, rangeOrder);

const PAYMENT_PURPOSES = Object.freeze(['BOOKING', 'TOP_UP']);
const PAYMENT_METHODS = Object.freeze(['ESEWA', 'WALLET']);
const PAYMENT_STATUSES = Object.freeze(['PENDING', 'COMPLETE', 'FAILED']);

const oneOf = (label, values) =>
  z.enum(values, { error: `${label} must be one of ${values.join(', ')}` }).optional();

/** GET /admin/payments: `q` matches the payer's email or name, a user id or a booking reference. */
const listPayments = z
  .strictObject({
    q: z.string().trim().max(254, { error: 'q must be at most 254 characters' }).optional(),
    activityId: positiveInt('activityId').optional(),
    purpose: oneOf('purpose', PAYMENT_PURPOSES),
    method: oneOf('method', PAYMENT_METHODS),
    status: oneOf('status', PAYMENT_STATUSES),
    ...dateRange,
    limit: positiveInt('limit').max(100, { error: 'limit must be at most 100' }).default(50),
    before: positiveInt('before').optional(),
  })
  .refine(fromBeforeTo, rangeOrder);

const updateReport = z.strictObject({
  status: z.enum(REPORT_STATUSES, { error: `status must be one of ${REPORT_STATUSES.join(', ')}` }),
});

// ---------- Activities ----------
const ACTIVITY_CATEGORIES = Object.freeze(['OUTDOORS', 'FOOD', 'GAMES', 'CULTURE', 'SPORTS']);
const MAX_SCHEDULE_SLOTS = 21;

const text = (label, max) =>
  z
    .string({ error: `${label} must be text` })
    .trim()
    .min(1, { error: `${label} is required` })
    .max(max, { error: `${label} must be at most ${max} characters` });

const wholeNumber = (label, min, max) =>
  z
    .number({ error: `${label} must be a number` })
    .int({ error: `${label} must be a whole number` })
    .min(min, { error: `${label} must be at least ${min}` })
    .max(max, { error: `${label} must be at most ${max}` });

/** One weekly session: weekday 1 = Monday ... 7 = Sunday, startTime "HH:MM" in Nepal time. */
const scheduleSlot = z.strictObject({
  weekday: wholeNumber('weekday', 1, 7),
  startTime: z
    .string({ error: 'startTime must be text' })
    .regex(/^([01]\d|2[0-3]):[0-5]\d$/, { error: 'startTime must be HH:MM (24-hour, Nepal time)' }),
});

const schedules = z
  .array(scheduleSlot, { error: 'schedules must be a list' })
  .min(1, { error: 'schedules needs at least one weekly time' })
  .max(MAX_SCHEDULE_SLOTS, { error: `schedules can have at most ${MAX_SCHEDULE_SLOTS} times` })
  .refine(
    (slots) => new Set(slots.map((s) => `${s.weekday} ${s.startTime}`)).size === slots.length,
    { error: 'schedules has the same weekday and time twice' },
  );

const activityFields = {
  title: text('title', 80),
  summary: text('summary', 160),
  description: text('description', 1500),
  category: z.enum(ACTIVITY_CATEGORIES, {
    error: `category must be one of ${ACTIVITY_CATEGORIES.join(', ')}`,
  }),
  hostName: text('hostName', 60),
  venueId: wholeNumber('venueId', 1, Number.MAX_SAFE_INTEGER),
  priceNpr: wholeNumber('priceNpr', 0, 100000),
  capacity: wholeNumber('capacity', 1, 1000),
  durationMinutes: wholeNumber('durationMinutes', 15, 720),
  imageKey: z
    .string({ error: 'imageKey must be text' })
    .regex(/^[a-z0-9_-]{1,40}$/, {
      error: 'imageKey must be 1-40 lowercase letters, digits, - or _',
    })
    .nullable(),
  isActive: z.boolean({ error: 'isActive must be true or false' }),
  schedules,
};

/** POST /admin/activities */
const createActivity = z.strictObject({
  ...activityFields,
  imageKey: activityFields.imageKey.default(null),
  isActive: activityFields.isActive.default(true),
});

/** PATCH /admin/activities/:id: any of the fields; `schedules` replaces the whole list. */
const updateActivity = z
  .strictObject(activityFields)
  .partial()
  .refine((body) => Object.keys(body).length > 0, { error: 'Nothing to change' });

/** GET /admin/activities */
const listActivities = z.strictObject({
  status: oneOf('status', ['ACTIVE', 'INACTIVE']),
  category: oneOf('category', ACTIVITY_CATEGORIES),
});

// ---------- Sessions and bookings ----------
const sessionTime = z.iso
  .datetime({ error: 'startsAt must be an ISO date-time', offset: true })
  .transform((value) => new Date(value));

const reason = z
  .string({ error: 'reason must be text' })
  .trim()
  .max(200, { error: 'reason must be at most 200 characters' })
  .transform((value) => value || null)
  .nullable()
  .optional();

/** GET /admin/activities/:id/bookings?startsAt= */
const sessionQuery = z.strictObject({ startsAt: sessionTime });

/** POST /admin/activities/:id/sessions/cancel */
const cancelSession = z.strictObject({ startsAt: sessionTime, reason });

/** POST /admin/activities/:id/sessions/reopen */
const reopenSession = z.strictObject({ startsAt: sessionTime });

/** POST /admin/bookings/:id/cancel */
const cancelBooking = z.strictObject({ reason });

// ---------- Developer tools (not in production) ----------
const demoBookings = z.strictObject({
  startsAt: sessionTime.optional(),
  count: wholeNumber('count', 0, 50).default(5),
  holds: wholeNumber('holds', 0, 50).default(0),
});

const walletCredit = z.strictObject({
  userId: wholeNumber('userId', 1, Number.MAX_SAFE_INTEGER),
  amountNpr: wholeNumber('amountNpr', 100, 25000),
});

module.exports = {
  sessionQuery,
  cancelSession,
  reopenSession,
  cancelBooking,
  demoBookings,
  walletCredit,
  ACTIVITY_CATEGORIES,
  listActivities,
  createActivity,
  updateActivity,
  REPORT_STATUSES,
  USER_STATUSES,
  VERIFICATION_STATUSES,
  listReports,
  listUsers,
  listVerifications,
  revenue,
  listPayments,
  idParams,
  updateReport,
};
