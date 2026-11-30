'use strict';

const { z } = require('zod');
const { cleanText, codePointLength } = require('../../utils/text');
const {
  INTENTIONS,
  GENDER_CODES,
  INTERESTS_MIN,
  INTERESTS_MAX,
  PHOTOS_MAX,
} = require('../meta/constants');

const id = (label) =>
  z
    .number({ error: `${label} must be a number` })
    .int({ error: `${label} must be a whole number` })
    .positive({ error: `${label} must be positive` });

const hasNoDuplicates = (values) => new Set(values).size === values.length;

/** Trimmed, inner whitespace collapsed, letters (any script), digits, space . ' - */
const displayName = z
  .string({ error: 'Display name must be text' })
  .transform((value) => value.trim().replace(/\s+/g, ' '))
  .pipe(
    z
      .string()
      .min(2, { error: 'Display name must be at least 2 characters' })
      .max(50, { error: 'Display name must be at most 50 characters' })
      .regex(/^[\p{L}\p{M}\p{N}][\p{L}\p{M}\p{N} .'-]*$/u, {
        error: "Use letters, numbers, spaces and . ' - only",
      }),
  );

/**
 * Up to 300 characters (code points), cleaned with utils/text.cleanText.
 * Empty text clears the bio.
 */
const bio = z
  .union([z.string({ error: 'Bio must be text' }), z.null()])
  .transform((value) => {
    if (value === null) return null;
    const cleaned = cleanText(value);
    return cleaned === '' ? null : cleaned;
  })
  .pipe(
    z.union([
      z.null(),
      z.string().refine((value) => codePointLength(value) <= 300, {
        error: 'Bio must be at most 300 characters',
      }),
    ]),
  );

/**
 * Partial update: send any subset of fields; omitted fields stay as they are.
 * Strict, so an unknown key (for example dateOfBirth, which cannot be changed
 * here) is reported instead of being silently ignored.
 */
const updateProfile = z
  .strictObject({
    displayName: displayName.optional(),
    gender: z.enum(GENDER_CODES, { error: 'Choose a gender from the list' }).optional(),
    bio: bio.optional(),
    intention: z.enum(INTENTIONS, { error: 'intention must be FRIENDS or DATING' }).optional(),
    areaId: id('areaId').optional(),
    showArea: z.boolean({ error: 'showArea must be true or false' }).optional(),
  })
  .refine((value) => Object.values(value).some((field) => field !== undefined), {
    error: 'Send at least one field to update',
  });

const setInterests = z.strictObject({
  interestIds: z
    .array(id('Interest id'), { error: 'interestIds must be a list' })
    .min(INTERESTS_MIN, { error: `Choose at least ${INTERESTS_MIN} interests` })
    .max(INTERESTS_MAX, { error: `Choose at most ${INTERESTS_MAX} interests` })
    .refine(hasNoDuplicates, { error: 'Each interest can be chosen once' }),
});

const photoOrder = z.strictObject({
  photoIds: z
    .array(id('Photo id'), { error: 'photoIds must be a list' })
    .min(1, { error: 'photoIds cannot be empty' })
    .max(PHOTOS_MAX, { error: `You can have at most ${PHOTOS_MAX} photos` })
    .refine(hasNoDuplicates, { error: 'Each photo can appear once' }),
});

const photoParams = z.object({
  id: z.coerce.number().pipe(id('Photo id')),
});

module.exports = { updateProfile, setInterests, photoOrder, photoParams };
