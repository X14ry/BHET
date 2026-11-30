'use strict';

/**
 * Multipart upload for a single photo in the field "photo".
 * Files are held in memory (max 5 MB) and never written to disk as uploaded;
 * only the re-encoded JPEG is stored (see utils/image.js).
 *
 * The client's Content-Type is only a first, cheap filter. The real check is
 * the magic-byte sniff plus full decode in the photo service.
 */
const multer = require('multer');
const ApiError = require('../utils/ApiError');

const MAX_PHOTO_BYTES = 5 * 1024 * 1024;
const PHOTO_FIELD = 'photo';
const ALLOWED_MIME_TYPES = Object.freeze(['image/jpeg', 'image/png', 'image/webp']);

const unsupportedType = () =>
  new ApiError(415, 'UNSUPPORTED_MEDIA_TYPE', 'Only JPEG, PNG or WebP images are accepted');

const parser = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: MAX_PHOTO_BYTES, files: 1, fields: 5, parts: 6 },
  fileFilter(req, file, callback) {
    if (ALLOWED_MIME_TYPES.includes(file.mimetype)) callback(null, true);
    else callback(unsupportedType());
  },
}).single(PHOTO_FIELD);

function toApiError(err) {
  if (err instanceof ApiError) return err;
  if (err instanceof multer.MulterError) {
    switch (err.code) {
      case 'LIMIT_FILE_SIZE':
        return new ApiError(413, 'FILE_TOO_LARGE', 'The photo must be 5 MB or smaller');
      case 'LIMIT_UNEXPECTED_FILE':
        return ApiError.unprocessable(
          `Send the image in a form field named "${PHOTO_FIELD}" (one file only)`,
          'UNEXPECTED_FIELD',
        );
      default:
        return ApiError.badRequest('The upload could not be read', 'BAD_UPLOAD');
    }
  }
  // busboy parse errors (truncated or malformed multipart bodies)
  return ApiError.badRequest('The upload could not be read', 'BAD_UPLOAD');
}

function uploadPhoto(req, res, next) {
  parser(req, res, (err) => {
    if (err) {
      next(toApiError(err));
      return;
    }
    if (!req.file) {
      next(
        ApiError.unprocessable(
          `Attach an image as multipart/form-data in the field "${PHOTO_FIELD}"`,
          'PHOTO_REQUIRED',
        ),
      );
      return;
    }
    next();
  });
}

module.exports = { uploadPhoto, MAX_PHOTO_BYTES, PHOTO_FIELD, ALLOWED_MIME_TYPES, unsupportedType };
