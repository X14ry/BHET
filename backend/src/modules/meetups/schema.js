'use strict';

const { z } = require('zod');
const { cleanText, codePointLength } = require('../../utils/text');
const { ACTIONS } = require('./stateMachine');

/** A plan must leave time to get there safely, and not be absurdly far ahead. */
const MIN_LEAD_MINUTES = 15;
const MAX_AHEAD_DAYS = 90;
const NOTE_MAX_LENGTH = 300;

const positiveId = (label) =>
  z
    .number({ error: `${label} must be a number` })
    .int({ error: `${label} must be a whole number` })
    .positive({ error: `${label} must be positive` });

const scheduledAt = z
  .string({ error: 'scheduledAt is required' })
  .pipe(
    z.iso.datetime({
      offset: true,
      error:
        'scheduledAt must be an ISO date-time with a time zone, e.g. 2026-11-28T16:00:00+05:45',
    }),
  )
  .transform((value) => new Date(value))
  .refine((date) => date.getTime() >= Date.now() + MIN_LEAD_MINUTES * 60_000, {
    error: `Choose a time at least ${MIN_LEAD_MINUTES} minutes from now`,
  })
  .refine((date) => date.getTime() <= Date.now() + MAX_AHEAD_DAYS * 86_400_000, {
    error: `Choose a time within the next ${MAX_AHEAD_DAYS} days`,
  });

/**
 * Optional short note ("I'll wear a red jacket"). Cleaned like chat text.
 * The place itself always comes from the venue list, never from free text.
 */
const note = z
  .union([z.string({ error: 'note must be text' }), z.null()])
  .transform((value) => {
    if (value === null) return null;
    const cleaned = cleanText(value);
    return cleaned === '' ? null : cleaned;
  })
  .pipe(
    z.union([
      z.null(),
      z.string().refine((value) => codePointLength(value) <= NOTE_MAX_LENGTH, {
        error: `note must be at most ${NOTE_MAX_LENGTH} characters`,
      }),
    ]),
  );

const idParams = z.object({
  id: z.coerce.number({ error: 'id must be a number' }).pipe(positiveId('id')),
});

const propose = z.strictObject({
  venueId: positiveId('venueId'),
  scheduledAt,
  note: note.optional(),
  // "Propose a change": replaces the open proposal of this connection.
  replacesPlanId: positiveId('replacesPlanId').optional(),
});

const act = z.strictObject({
  action: z.enum(ACTIONS, { error: `action must be one of ${ACTIONS.join(', ')}` }),
});

const PLAN_STATUSES = ['PROPOSED', 'ACCEPTED', 'DECLINED', 'CANCELLED', 'COMPLETED'];

/** `?status=PROPOSED,ACCEPTED` (comma-separated). */
const listMine = z.strictObject({
  status: z
    .string()
    .transform((value) => value.split(',').map((s) => s.trim().toUpperCase()))
    .pipe(
      z.array(z.enum(PLAN_STATUSES, { error: `status must be from ${PLAN_STATUSES.join(', ')}` })),
    )
    .optional(),
});

module.exports = { MIN_LEAD_MINUTES, MAX_AHEAD_DAYS, idParams, propose, act, listMine };
