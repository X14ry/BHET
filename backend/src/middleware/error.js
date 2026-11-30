'use strict';

const { ZodError } = require('zod');
const ApiError = require('../utils/ApiError');
const logger = require('../config/logger');

/** 404 for any route that no router handled. */
function notFound(req, res, next) {
  next(ApiError.notFound(`Route ${req.method} ${req.path} not found`));
}

function sendError(res, status, code, message, details) {
  const body = { error: { code, message } };
  if (details !== undefined) body.error.details = details;
  res.status(status).json(body);
}

/**
 * Central error handler. Maps known errors to the API envelope; anything
 * unexpected becomes a generic 500 and is logged (without request bodies).
 */
function errorHandler(err, req, res, next) {
  if (res.headersSent) {
    next(err);
    return;
  }

  if (err instanceof ApiError) {
    sendError(res, err.status, err.code, err.message, err.details);
    return;
  }

  if (err instanceof ZodError) {
    const details = err.issues.map((issue) => ({
      path: issue.path.join('.'),
      message: issue.message,
    }));
    sendError(res, 422, 'VALIDATION_ERROR', 'Some fields are invalid', details);
    return;
  }

  if (err.type === 'entity.parse.failed') {
    sendError(res, 400, 'INVALID_JSON', 'Request body is not valid JSON');
    return;
  }

  if (err.type === 'entity.too.large') {
    sendError(res, 413, 'PAYLOAD_TOO_LARGE', 'Request body is too large');
    return;
  }

  (req.log || logger).error({ err }, 'Unhandled error');
  sendError(res, 500, 'INTERNAL_ERROR', 'Something went wrong. Please try again.');
}

module.exports = { notFound, errorHandler };
