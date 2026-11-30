'use strict';

const { z } = require('zod');
const { cleanText } = require('../../utils/text');

/** Spaces, dashes, dots and brackets are removed; then optional "+" and 7-15 digits (E.164 length). */
const phone = z
  .string({ error: 'phone must be text' })
  .transform((value) => value.replace(/[\s().-]/g, ''))
  .pipe(
    z
      .string()
      .regex(/^\+?\d{7,15}$/, { error: 'Enter a valid phone number, e.g. +977 9812345678' }),
  );

const email = z
  .string({ error: 'email must be text' })
  .trim()
  .toLowerCase()
  .max(254, { error: 'Email is too long' })
  .pipe(z.email({ error: 'Enter a valid email address' }));

const create = z
  .strictObject({
    name: z
      .string({ error: 'name is required' })
      .transform((value) => cleanText(value).replace(/\s+/g, ' '))
      .pipe(
        z
          .string()
          .min(1, { error: 'name is required' })
          .max(80, { error: 'name must be at most 80 characters' }),
      ),
    phone: phone.optional(),
    email: email.optional(),
  })
  .refine((value) => value.phone || value.email, {
    error: 'Give a phone number or an email address',
    path: ['phone'],
  });

const idParams = z.object({
  id: z.coerce
    .number({ error: 'id must be a number' })
    .int({ error: 'id must be a whole number' })
    .positive({ error: 'id must be positive' }),
});

module.exports = { create, idParams };
