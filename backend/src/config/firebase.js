'use strict';

/**
 * Lazily initialised Firebase Admin app. Only loaded when a Firebase feature
 * is switched on (STORAGE_DRIVER=firebase now, FCM_ENABLED=true in Phase 5),
 * so the API runs with zero Firebase setup by default. env.js already
 * requires FIREBASE_SERVICE_ACCOUNT_PATH whenever one of those flags is set.
 */
const fs = require('fs');
const path = require('path');
const { env, BACKEND_ROOT } = require('./env');

let app;

function getFirebaseApp() {
  if (app) return app;
  const { initializeApp, cert } = require('firebase-admin/app');
  const file = path.resolve(BACKEND_ROOT, env.FIREBASE_SERVICE_ACCOUNT_PATH);
  let serviceAccount;
  try {
    serviceAccount = JSON.parse(fs.readFileSync(file, 'utf8'));
  } catch (err) {
    throw new Error(
      `Cannot read the Firebase service account at ${file} (FIREBASE_SERVICE_ACCOUNT_PATH): ${err.message}`,
    );
  }
  app = initializeApp({
    credential: cert(serviceAccount),
    storageBucket: env.FIREBASE_STORAGE_BUCKET,
  });
  return app;
}

module.exports = { getFirebaseApp };
