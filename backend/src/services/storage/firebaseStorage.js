'use strict';

/**
 * Optional storage (STORAGE_DRIVER=firebase): objects in a Firebase Storage
 * bucket under `photos/`. Each object gets a random download token, and the
 * stored URL is the standard Firebase download URL, so the bucket itself can
 * stay private (no public ACLs needed).
 */
const crypto = require('crypto');

const OBJECT_PREFIX = 'photos/';

class FirebaseStorageAdapter {
  /** `bucket` is a @google-cloud/storage Bucket (injectable for tests). */
  constructor({ bucket }) {
    this.bucket = bucket;
  }

  static fromEnv() {
    const { getStorage } = require('firebase-admin/storage');
    const { getFirebaseApp } = require('../../config/firebase');
    return new FirebaseStorageAdapter({ bucket: getStorage(getFirebaseApp()).bucket() });
  }

  downloadUrl(objectName, token) {
    return (
      `https://firebasestorage.googleapis.com/v0/b/${this.bucket.name}/o/` +
      `${encodeURIComponent(objectName)}?alt=media&token=${token}`
    );
  }

  async save({ key, buffer, contentType }) {
    const objectName = `${OBJECT_PREFIX}${key}`;
    const token = crypto.randomUUID();
    await this.bucket.file(objectName).save(buffer, {
      resumable: false,
      contentType,
      metadata: {
        cacheControl: 'public, max-age=604800',
        metadata: { firebaseStorageDownloadTokens: token },
      },
    });
    return { key: objectName, url: this.downloadUrl(objectName, token) };
  }

  async remove(key) {
    if (!key.startsWith(OBJECT_PREFIX)) throw new Error(`Unexpected storage key: ${key}`);
    await this.bucket.file(key).delete({ ignoreNotFound: true });
  }
}

module.exports = { FirebaseStorageAdapter, OBJECT_PREFIX };
