'use strict';

/**
 * StorageService: the single entry point for storing user photos.
 *
 *   storage.save({ key, buffer, contentType }) -> { key, url }
 *   storage.remove(key)
 *   publicUrl(url) -> absolute URL for clients
 *
 * Driver from STORAGE_DRIVER: "local" (default, zero setup) or "firebase".
 */
const crypto = require('crypto');
const { env } = require('../../config/env');
const { LocalDiskStorage } = require('./localDisk');

let instance;

function getStorage() {
  if (!instance) {
    if (env.STORAGE_DRIVER === 'firebase') {
      const { FirebaseStorageAdapter } = require('./firebaseStorage');
      instance = FirebaseStorageAdapter.fromEnv();
    } else {
      instance = new LocalDiskStorage({ directory: env.UPLOAD_DIR_ABS });
    }
  }
  return instance;
}

/** 128 random bits; never derived from the user's file name. */
function newPhotoKey() {
  return `${crypto.randomBytes(16).toString('hex')}.jpg`;
}

/** Local URLs are stored relative ("/uploads/..."); prefix them with PUBLIC_BASE_URL. */
function publicUrl(url) {
  return url.startsWith('/') ? `${env.PUBLIC_BASE_URL}${url}` : url;
}

module.exports = { getStorage, newPhotoKey, publicUrl };
