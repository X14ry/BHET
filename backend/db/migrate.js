'use strict';

/**
 * Minimal migration runner.
 *
 *   npm run migrate                       apply pending migrations in db/migrations (NNN_name.sql)
 *   npm run migrate -- --fresh            drop and recreate the database first (refused in production)
 *   npm run migrate:down                  roll back the latest migration
 *   npm run migrate:down -- --steps 3     roll back the latest 3
 *   npm run migrate:down -- --to 008      roll back everything newer than 008 (008 stays)
 *
 * Applied files are recorded in `schema_migrations` with a checksum; editing an
 * applied file is an error (add a new migration instead). MySQL DDL is not
 * transactional, so if a migration fails halfway in development, fix it and run
 * `npm run db:reset`.
 *
 * Down migrations: from 008 on, every `NNN_name.sql` must have a matching
 * `down/NNN_name.down.sql` that undoes it; the runner refuses to start without
 * one. Migrations 001-007 predate this rule and cannot be rolled back. Rolling
 * back with NODE_ENV=production needs `--confirm` (take a backup first).
 */
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const mysql = require('mysql2/promise');
const { env } = require('../src/config/env');
const { describeDbError } = require('../src/utils/dbErrors');

const MIGRATIONS_DIR = path.join(__dirname, 'migrations');
const MIGRATION_FILE = /^(\d{3})_[\w-]+\.sql$/;
/** The first migration that must ship with a down file. */
const FIRST_REVERSIBLE = 8;

function readSql(file) {
  // Normalise line endings so checksums match on Windows and Unix checkouts.
  return fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n');
}

/** `down/NNN_name.down.sql` for `NNN_name.sql`. */
function downFileFor(dir, file) {
  return path.join(dir, 'down', file.replace(/\.sql$/, '.down.sql'));
}

/**
 * Every migration in `dir`, in order: `{ file, number, sql, checksum, downPath }`.
 * `downPath` is null when there is no down file. Throws when a migration that
 * must be reversible (number >= FIRST_REVERSIBLE) has no down file.
 */
function readMigrations(dir = MIGRATIONS_DIR) {
  const migrations = fs
    .readdirSync(dir)
    .filter((file) => MIGRATION_FILE.test(file))
    .sort()
    .map((file) => {
      const sql = readSql(path.join(dir, file));
      const checksum = crypto.createHash('sha256').update(sql).digest('hex');
      const downPath = downFileFor(dir, file);
      return {
        file,
        number: Number(MIGRATION_FILE.exec(file)[1]),
        sql,
        checksum,
        downPath: fs.existsSync(downPath) ? downPath : null,
      };
    });
  const missing = migrations.filter((m) => m.number >= FIRST_REVERSIBLE && !m.downPath);
  if (missing.length) {
    throw new Error(
      `Missing down migration for ${missing.map((m) => m.file).join(', ')}. ` +
        `Every migration from ${String(FIRST_REVERSIBLE).padStart(3, '0')} on needs ` +
        'db/migrations/down/NNN_name.down.sql.',
    );
  }
  return migrations;
}

async function connect() {
  return mysql.createConnection({
    host: env.DB_HOST,
    port: env.DB_PORT,
    user: env.DB_USER,
    password: env.DB_PASSWORD,
    multipleStatements: true,
    charset: 'UTF8MB4_UNICODE_CI',
    timezone: 'Z',
  });
}

/** DB_NAME is validated by env.js to contain only [A-Za-z0-9_], so it is safe to quote. */
const quotedDb = () => `\`${env.DB_NAME}\``;

async function ensureTrackingTable(connection) {
  await connection.query(`
    CREATE TABLE IF NOT EXISTS schema_migrations (
      version     VARCHAR(255) NOT NULL,
      checksum    CHAR(64)     NOT NULL,
      applied_at  DATETIME(3)  NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
      PRIMARY KEY (version)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci
  `);
}

async function runMigrations({ fresh = false, log = console.log, dir = MIGRATIONS_DIR } = {}) {
  if (fresh && env.NODE_ENV === 'production') {
    throw new Error('--fresh is not allowed when NODE_ENV=production');
  }
  const migrations = readMigrations(dir);
  const connection = await connect();

  const applied = [];
  try {
    if (fresh) {
      log(`Dropping database ${env.DB_NAME} (--fresh)`);
      await connection.query(`DROP DATABASE IF EXISTS ${quotedDb()}`);
    }
    await connection.query(
      `CREATE DATABASE IF NOT EXISTS ${quotedDb()} CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci`,
    );
    await connection.query(`USE ${quotedDb()}`);
    await connection.query("SET time_zone = '+00:00'");
    await ensureTrackingTable(connection);

    const [rows] = await connection.query('SELECT version, checksum FROM schema_migrations');
    const done = new Map(rows.map((row) => [row.version, row.checksum]));

    for (const migration of migrations) {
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

/** Rolling back production data must be asked for explicitly. */
function assertRollbackAllowed(nodeEnv, confirm) {
  if (nodeEnv === 'production' && !confirm) {
    throw new Error(
      'Rolling back with NODE_ENV=production needs --confirm (take a database backup first).',
    );
  }
}

/**
 * Rolls back applied migrations, newest first, and returns the files rolled back.
 *
 * - `steps`: how many to roll back (default 1). Ignored when `to` is given.
 * - `to`: a migration number; everything applied after it is rolled back.
 * - `confirm`: required when NODE_ENV=production.
 *
 * Nothing is rolled back unless every target has a down file in `dir`.
 */
async function rollbackMigrations({
  steps = 1,
  to = null,
  confirm = false,
  log = console.log,
  dir = MIGRATIONS_DIR,
} = {}) {
  assertRollbackAllowed(env.NODE_ENV, confirm);
  if (to === null && (!Number.isInteger(steps) || steps < 1)) {
    throw new Error('--steps must be a whole number of 1 or more');
  }
  if (to !== null && (!Number.isInteger(to) || to < 0)) {
    throw new Error('--to must be a migration number such as 008');
  }

  const byFile = new Map(readMigrations(dir).map((m) => [m.file, m]));
  const connection = await connect();
  const rolledBack = [];
  try {
    await connection.query(`USE ${quotedDb()}`);
    await connection.query("SET time_zone = '+00:00'");
    await ensureTrackingTable(connection);

    const [rows] = await connection.query(
      'SELECT version FROM schema_migrations ORDER BY version DESC',
    );
    const applied = rows.map((row) => row.version);
    const targets =
      to === null
        ? applied.slice(0, steps)
        : applied.filter((file) => {
            const match = MIGRATION_FILE.exec(file);
            return match && Number(match[1]) > to;
          });

    const plan = targets.map((file) => {
      const migration = byFile.get(file);
      if (!migration?.downPath) {
        throw new Error(
          `Cannot roll back ${file}: it has no down migration` +
            (migration ? '.' : ` in ${path.relative(process.cwd(), dir) || dir}.`),
        );
      }
      return { file, sql: readSql(migration.downPath) };
    });

    for (const { file, sql } of plan) {
      log(`Rolling back ${file}`);
      try {
        await connection.query(sql);
      } catch (err) {
        err.message = `${file} (down): ${err.message}`;
        throw err;
      }
      await connection.query('DELETE FROM schema_migrations WHERE version = ?', [file]);
      rolledBack.push(file);
    }
  } finally {
    await connection.end();
  }

  log(
    rolledBack.length ? `Rolled back ${rolledBack.length} migration(s).` : 'Nothing to roll back.',
  );
  return rolledBack;
}

/** Reads `--name value` from argv; undefined when absent. */
function argValue(argv, name) {
  const index = argv.indexOf(name);
  return index === -1 ? undefined : argv[index + 1];
}

function parseRollbackArgs(argv) {
  const steps = argValue(argv, '--steps');
  const to = argValue(argv, '--to');
  return {
    steps: steps === undefined ? 1 : Number(steps),
    to: to === undefined ? null : Number(to),
    confirm: argv.includes('--confirm'),
  };
}

if (require.main === module) {
  const argv = process.argv.slice(2);
  const task = argv.includes('--down')
    ? rollbackMigrations(parseRollbackArgs(argv))
    : runMigrations({ fresh: argv.includes('--fresh') });
  task
    .then(() => process.exit(0))
    .catch((err) => {
      console.error(`Migration failed: ${describeDbError(err, env)}`);
      process.exit(1);
    });
}

module.exports = {
  runMigrations,
  rollbackMigrations,
  readMigrations,
  parseRollbackArgs,
  assertRollbackAllowed,
  FIRST_REVERSIBLE,
  MIGRATIONS_DIR,
};
