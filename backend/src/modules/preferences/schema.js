'use strict';

const { z } = require('zod');
const {
  GENDER_CODES,
  DISTANCE_BANDS_KM,
  PREFERENCE_AGE_MIN,
  PREFERENCE_AGE_MAX,
} = require('../meta/constants');

const age = (label) =>
  z
    .number({ error: `${label} must be a number` })
    .int({ error: `${label} must be a whole number` })
    .min(PREFERENCE_AGE_MIN, { error: `${label} must be at least ${PREFERENCE_AGE_MIN}` })
    .max(PREFERENCE_AGE_MAX, { error: `${label} must be at most ${PREFERENCE_AGE_MAX}` });

/**
 * Partial update, merged with the current (or default) preferences. The
 * service checks ageMin <= ageMax on the merged result.
 */
const updatePreferences = z
  .strictObject({
    intentionFilter: z
      .enum(['FRIENDS', 'DATING', 'ANY'], {
        error: 'intentionFilter must be FRIENDS, DATING or ANY',
      })
      .optional(),
    ageMin: age('ageMin').optional(),
    ageMax: age('ageMax').optional(),
    // null = anywhere
    maxDistanceKm: z
      .union([z.literal(DISTANCE_BANDS_KM), z.null()], {
        error: `maxDistanceKm must be one of ${DISTANCE_BANDS_KM.join(', ')} or null (anywhere)`,
      })
      .optional(),
    // null = everyone
    showGender: z
      .union(
        [
          z
            .array(z.enum(GENDER_CODES, { error: 'Unknown gender' }))
            .min(1, { error: 'Choose at least one, or send null for everyone' })
            .refine((values) => new Set(values).size === values.length, {
              error: 'Each gender can be chosen once',
            }),
          z.null(),
        ],
        { error: 'showGender must be a list of genders or null (everyone)' },
      )
      .optional(),
  })
  .refine((value) => Object.values(value).some((field) => field !== undefined), {
    error: 'Send at least one field to update',
  });

module.exports = { updatePreferences };
