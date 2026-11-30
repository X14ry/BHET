'use strict';

/**
 * Minimal migration runner.
 *
 *   npm run migrate            apply pending migrations in db/migrations (NNN_name.sql)
 *   npm run migrate -- --fresh drop and recreate the database first (refused in production)
 *
 * Applied files are recorded in `schema_migrations` with a checksum; editing an
 * applied file is an error (add a new migration instead). MySQL DDL is not
 * transactional, so if a migration fails halfway in development, fix it and run
 * `npm run db:reset`.
 */
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const mysql = require('mysql2/promise');
const { env } = require('../src/config/env');
const { describeDbError } = require('../src/utils/dbErrors');

const MIGRATIONS_DIR = path.join(__dirname, 'migrations');
const MIGRATION_FILE = /^\d{3}_[\w-]+\.sql$/;

function readMigrations() {
  return fs
    .readdirSync(MIGRATIONS_DIR)
    .filter((file) => MIGRATION_FILE.test(file))
    .sort()
    .map((file) => {
      // Normalise line endings so checksums match on Windows and Unix checkouts.
      const sql = fs.readFileSync(path.join(MIGRATIONS_DIR, file), 'utf8').replace(/\r\n/g, '\n');
      const checksum = crypto.createHash('sha256').update(sql).digest('hex');
      return { file, sql, checksum };
    });
}

async function runMigrations({ fresh = false, log = console.log } = {}) {
  if (fresh && env.NODE_ENV === 'production') {
    throw new Error('--fresh is not allowed when NODE_ENV=production');
  }

  const connection = await mysql.createConnection({
    host: env.DB_HOST,
    port: env.DB_PORT,
    user: env.DB_USER,
    password: env.DB_PASSWORD,
    multipleStatements: true,
    charset: 'UTF8MB4_UNICODE_CI',
    timezone: 'Z',
  });

  const applied = [];
  try {
    // DB_NAME is validated by env.js to contain only [A-Za-z0-9_], so it is safe to quote here.
    const db = `\`${env.DB_NAME}\``;
    if (fresh) {
      log(`Dropping database ${env.DB_NAME} (--fresh)`);
      await connection.query(`DROP DATABASE IF EXISTS ${db}`);
    }
    await connection.query(
      `CREATE DATABASE IF NOT EXISTS ${db} CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci`,
    );
    await connection.query(`USE ${db}`);
    await connection.query("SET time_zone = '+00:00'");
    await connection.query(`
      CREATE TABLE IF NOT EXISTS schema_migrations (
        version     VARCHAR(255) NOT NULL,
        checksum    CHAR(64)     NOT NULL,
        applied_at  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
        PRIMARY KEY (version)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
    `);

    const [rows] = await connection.query('SELECT version, checksum FROM schema_migrations');
    const done = new Map(rows.map((row) => [row.version, row.checksum]));

    for (const migration of readMigrations()) {
      if (done.has(migration.file)) {
        if (done.get(migration.file) !== migration.checksum) {
          throw new Error(
            `Migration ${migration.file} changed after it was applied. ` +
              'Create a new migration instead, or run `npm run db:reset` in development.',
          );
        }
        continue;
      }
      log(`Applying ${migration.file}`);
      try {
        await connection.query(migration.sql);
      } catch (err) {
        err.message = `${migration.file}: ${err.message}`;
        throw err;
      }
      await connection.query('INSERT INTO schema_migrations (version, checksum) VALUES (?, ?)', [
        migration.file,
        migration.checksum,
      ]);
      applied.push(migration.file);
    }
  } finally {
    await connection.end();
  }

  log(applied.length ? `Applied ${applied.length} migration(s).` : 'Database is up to date.');
  return applied;
}

if (require.main === module) {
  runMigrations({ fresh: process.argv.includes('--fresh') })
    .then(() => process.exit(0))
    .catch((err) => {
      console.error(`Migration failed: ${describeDbError(err, env)}`);
      process.exit(1);
    });
}

module.exports = { runMigrations };
