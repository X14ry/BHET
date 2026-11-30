'use strict';

/**
 * Validates request parts with zod schemas and replaces them with the parsed
 * (trimmed, normalised, unknown-keys-stripped) values.
 *
 *   router.post('/login', validate({ body: loginSchema }), handler)
 *
 * A failure throws a ZodError, which the error handler turns into
 * 422 VALIDATION_ERROR with per-field details.
 */
const PARTS = ['params', 'query', 'body'];

function validate(schemas) {
  return function validateRequest(req, res, next) {
    try {
      for (const part of PARTS) {
        if (schemas[part]) req[part] = schemas[part].parse(req[part] ?? {});
      }
      next();
    } catch (err) {
      next(err);
    }
  };
}

module.exports = validate;
