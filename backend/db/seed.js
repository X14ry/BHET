'use strict';

/**
 * Seed runner: `npm run seed`
 *
 * Runs every file in db/seeds in name order. All seeds are idempotent, so
 * running this twice is safe.
 *   - NNN_name.sql  executed as one transaction
 *   - NNN_name.js   must export `async function ({ connection, env, log })`
 *                   and is called inside one transaction
 */
const fs = require('fs');
const path = require('path');
const mysql = require('mysql2/promise');
const { env } = require('../src/config/env');
const { describeDbError } = require('../src/utils/dbErrors');

const SEEDS_DIR = path.join(__dirname, 'seeds');
const SEED_FILE = /^\d{3}_[\w-]+\.(sql|js)$/;

async function assertMigrated(connection) {
  const [rows] = await connection.query(
    `SELECT COUNT(*) AS count FROM information_schema.tables
     WHERE table_schema = ? AND table_name = 'schema_migrations'`,
    [env.DB_NAME],
  );
  if (rows[0].count === 0) {
    throw new Error('No migrations found in this database. Run `npm run migrate` first.');
  }
}

/** `exclude`: seed file names to skip (the test setup skips the demo users). */
async function runSeeds({ log = console.log, exclude = [] } = {}) {
  const connection = await mysql.createConnection({
    host: env.DB_HOST,
    port: env.DB_PORT,
    user: env.DB_USER,
    password: env.DB_PASSWORD,
    database: env.DB_NAME,
    multipleStatements: true,
    charset: 'UTF8MB4_UNICODE_CI',
    timezone: 'Z',
  });

  try {
    await connection.query("SET time_zone = '+00:00'");
    await assertMigrated(connection);

    const files = fs
      .readdirSync(SEEDS_DIR)
      .filter((file) => SEED_FILE.test(file) && !exclude.includes(file))
      .sort();

    for (const file of files) {
      log(`Seeding ${file}`);
      const fullPath = path.join(SEEDS_DIR, file);
      await connection.beginTransaction();
      try {
        if (file.endsWith('.sql')) {
          await connection.query(fs.readFileSync(fullPath, 'utf8'));
        } else {
          const seed = require(fullPath);
          await seed({ connection, env, log });
        }
        await connection.commit();
      } catch (err) {
        await connection.rollback();
        err.message = `${file}: ${err.message}`;
        throw err;
      }
    }
    log(`Seeded ${files.length} file(s).`);
  } finally {
    await connection.end();
  }
}

if (require.main === module) {
  runSeeds()
    .then(() => process.exit(0))
    .catch((err) => {
      console.error(`Seeding failed: ${describeDbError(err, env)}`);
      process.exit(1);
    });
}

module.exports = { runSeeds };
