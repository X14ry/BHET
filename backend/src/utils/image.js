'use strict';

/**
 * Photo processing. Every upload is identified by its magic bytes (never by
 * file name or the client's Content-Type), then fully decoded and re-encoded
 * by sharp:
 *   - EXIF orientation is applied, then ALL metadata (EXIF, GPS, XMP, ICC) is
 *     dropped (sharp keeps none unless asked to),
 *   - resized to fit within 1080 x 1080 (never enlarged),
 *   - transparency flattened onto white, output as JPEG.
 * Re-encoding also neutralises files that only pretend to be images.
 */
const sharp = require('sharp');

sharp.cache(false);

const MAX_DIMENSION = 1080;
/** Rejects "decompression bombs": small files that decode to enormous images. */
const MAX_INPUT_PIXELS = 40_000_000;
const JPEG_QUALITY = 82;

const SIGNATURES = [
  { type: 'jpeg', test: (b) => b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff },
  {
    type: 'png',
    test: (b) =>
      b.length >= 8 &&
      b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])),
  },
  {
    type: 'webp',
    test: (b) =>
      b.length >= 12 &&
      b.subarray(0, 4).toString('latin1') === 'RIFF' &&
      b.subarray(8, 12).toString('latin1') === 'WEBP',
  },
];

/** 'jpeg' | 'png' | 'webp', or null for anything else. */
function detectImageType(buffer) {
  const match = SIGNATURES.find((signature) => signature.test(buffer));
  return match ? match.type : null;
}

class InvalidImageError extends Error {
  constructor(message, cause) {
    super(message);
    this.name = 'InvalidImageError';
    this.cause = cause;
  }
}

/** Returns `{ buffer, width, height, contentType }`; throws InvalidImageError for undecodable input. */
async function processPhoto(input) {
  try {
    const { data, info } = await sharp(input, {
      failOn: 'error',
      limitInputPixels: MAX_INPUT_PIXELS,
    })
      .rotate()
      .resize({
        width: MAX_DIMENSION,
        height: MAX_DIMENSION,
        fit: 'inside',
        withoutEnlargement: true,
      })
      .flatten({ background: '#ffffff' })
      .jpeg({ quality: JPEG_QUALITY, mozjpeg: true })
      .toBuffer({ resolveWithObject: true });
    return { buffer: data, width: info.width, height: info.height, contentType: 'image/jpeg' };
  } catch (err) {
    throw new InvalidImageError('Image could not be decoded', err);
  }
}

module.exports = {
  MAX_DIMENSION,
  MAX_INPUT_PIXELS,
  detectImageType,
  processPhoto,
  InvalidImageError,
};
