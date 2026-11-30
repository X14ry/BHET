'use strict';

/**
 * Runs once before the whole test suite: recreates the test database
 * (DB_NAME must end with "_test", enforced by env.js) and seeds catalogs.
 */
module.exports = async function globalSetup() {
  process.env.NODE_ENV = 'test';
  const { runMigrations } = require('../../db/migrate');
  const { runSeeds } = require('../../db/seed');
  const quiet = () => {};
  await runMigrations({ fresh: true, log: quiet });
  // Demo users would show up in every discovery test; tests/demoUsers.test.js seeds them on its own.
  await runSeeds({ log: quiet, exclude: ['002_demo_users.js'] });
};
