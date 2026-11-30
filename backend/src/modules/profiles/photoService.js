'use strict';

/**
 * Photo pipeline: sniff magic bytes -> decode + re-encode with sharp (EXIF and
 * GPS removed, max 1080 px, JPEG) -> store under a random key -> insert row.
 *
 * Positions are always compact (1..n, n <= 4). All photo writes of a user run
 * under a lock on their users row, so parallel uploads can't exceed 4.
 */
const { withTransaction } = require('../../config/db');
const logger = require('../../config/logger');
const ApiError = require('../../utils/ApiError');
const { detectImageType, processPhoto, InvalidImageError } = require('../../utils/image');
const { unsupportedType } = require('../../middleware/upload');
const { getStorage, newPhotoKey } = require('../../services/storage');
const { PHOTOS_MAX } = require('../meta/constants');
const { toPhotoDto } = require('./service');
const repo = require('./repo');

const limitReached = () =>
  ApiError.conflict(
    `You already have ${PHOTOS_MAX} photos. Delete one before adding another.`,
    'PHOTO_LIMIT_REACHED',
  );

async function removeQuietly(key) {
  try {
    await getStorage().remove(key);
  } catch (err) {
    logger.error({ err, key }, 'Could not remove a stored photo');
  }
}

async function addPhoto(userId, file) {
  // Cheap check first, so a full account doesn't pay for image processing.
  if ((await repo.countPhotos(userId)) >= PHOTOS_MAX) throw limitReached();
  if (!detectImageType(file.buffer)) throw unsupportedType();

  let processed;
  try {
    processed = await processPhoto(file.buffer);
  } catch (err) {
    if (err instanceof InvalidImageError) {
      throw ApiError.unprocessable(
        'This file is damaged or too large in pixels to be a photo',
        'INVALID_IMAGE',
      );
    }
    throw err;
  }

  const saved = await getStorage().save({
    key: newPhotoKey(),
    buffer: processed.buffer,
    contentType: processed.contentType,
  });

  try {
    const row = await withTransaction(async (db) => {
      await repo.lockUser(userId, db);
      const count = await repo.countPhotos(userId, db);
      if (count >= PHOTOS_MAX) throw limitReached();
      const position = count + 1;
      const id = await repo.insertPhoto(
        { userId, url: saved.url, storageKey: saved.key, position },
        db,
      );
      return { id, url: saved.url, position };
    });
    return toPhotoDto(row);
  } catch (err) {
    await removeQuietly(saved.key);
    throw err;
  }
}

async function deletePhoto(userId, photoId) {
  const removed = await withTransaction(async (db) => {
    await repo.lockUser(userId, db);
    const photo = await repo.findPhotoForUser(photoId, userId, db);
    if (!photo) return null;
    await repo.deletePhoto(photo.id, userId, db);
    const remaining = await repo.listPhotos(userId, db);
    await repo.setPhotoPositions(
      userId,
      remaining.map((p) => p.id),
      db,
    );
    return photo;
  });
  // Another user's photo id looks exactly like a missing one (no IDOR oracle).
  if (!removed) throw ApiError.notFound('Photo not found', 'PHOTO_NOT_FOUND');
  // The file goes after the commit: a failure here leaves an orphan file, never a broken row.
  await removeQuietly(removed.storage_key);
}

async function reorderPhotos(userId, photoIds) {
  const photos = await withTransaction(async (db) => {
    await repo.lockUser(userId, db);
    const current = await repo.listPhotos(userId, db);
    const owned = new Set(current.map((p) => p.id));
    if (photoIds.length !== current.length || !photoIds.every((id) => owned.has(id))) {
      throw ApiError.unprocessable(
        'photoIds must list each of your photos exactly once',
        'INVALID_PHOTO_ORDER',
      );
    }
    await repo.setPhotoPositions(userId, photoIds, db);
    return repo.listPhotos(userId, db);
  });
  return photos.map(toPhotoDto);
}

module.exports = { addPhoto, deletePhoto, reorderPhotos };
