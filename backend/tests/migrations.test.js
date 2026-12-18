'use strict';

/**
 * The migration runner: down migrations and rollback.
 *
 * Fixture migrations (tests/fixtures/migrations, numbered 9xx, tables named
 * zz_fixture_*) are applied to the test database and rolled back again, so
 * the database is left as globalSetup made it.
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
const { pool, closePool } = require('../src/config/db');
const { env } = require('../src/config/env');
const {
  runMigrations,
  rollbackMigrations,
  readMigrations,
  parseRollbackArgs,
  assertRollbackAllowed,
  FIRST_REVERSIBLE,
  MIGRATIONS_DIR,
} = require('../db/migrate');
const { runSeeds } = require('../db/seed');

const FIXTURES = path.join(__dirname, 'fixtures', 'migrations');
const quiet = () => {};

async function appliedVersions() {
  const [rows] = await pool.query('SELECT version FROM schema_migrations ORDER BY version');
  return rows.map((row) => row.version);
}

async function fixtureColumns() {
  const [rows] = await pool.query(
    `SELECT COLUMN_NAME AS name FROM information_schema.columns
     WHERE table_schema = ? AND table_name = 'zz_fixture_widgets' ORDER BY ORDINAL_POSITION`,
    [env.DB_NAME],
  );
  return rows.map((row) => row.name);
}

/** Tables, columns (with types) and indexes of the test database, as one comparable list. */
async function schemaSnapshot() {
  const [columns] = await pool.query(
    `SELECT CONCAT_WS(' ', table_name, column_name, column_type, is_nullable,
                      IFNULL(column_default, 'NULL'), extra) AS line
     FROM information_schema.columns WHERE table_schema = ?`,
    [env.DB_NAME],
  );
  const [indexes] = await pool.query(
    `SELECT CONCAT_WS(' ', table_name, index_name, seq_in_index, column_name, non_unique) AS line
     FROM information_schema.statistics WHERE table_schema = ?`,
    [env.DB_NAME],
  );
  return [...columns, ...indexes].map((row) => row.line).sort();
}

const tempDirs = [];

function tempMigrationsDir(files) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'bhet-migrations-'));
  tempDirs.push(dir);
  fs.mkdirSync(path.join(dir, 'down'));
  for (const [name, sql] of Object.entries(files)) fs.writeFileSync(path.join(dir, name), sql);
  return dir;
}

afterAll(async () => {
  for (const dir of tempDirs) fs.rmSync(dir, { recursive: true, force: true });
  // Leave the database clean even if a test failed halfway.
  await pool.query('DROP TABLE IF EXISTS zz_fixture_widgets');
  await pool.query("DELETE FROM schema_migrations WHERE version LIKE '9%fixture%'");
  await closePool();
});

describe('down migration files', () => {
  it('exist for every migration from 008 on', () => {
    const migrations = readMigrations(MIGRATIONS_DIR);
    expect(migrations.length).toBeGreaterThanOrEqual(7);
    for (const m of migrations.filter((x) => x.number >= FIRST_REVERSIBLE)) {
      expect(m.downPath).not.toBeNull();
    }
  });

  it('are required: the runner refuses a reversible migration without one', () => {
    const dir = tempMigrationsDir({ '950_no_down.sql': 'SELECT 1;' });
    expect(() => readMigrations(dir)).toThrow(/Missing down migration for 950_no_down\.sql/);
    // ...and migrate refuses before touching the database.
    return expect(runMigrations({ dir, log: quiet })).rejects.toThrow(/Missing down migration/);
  });

  it('are not required before 008, and README files are ignored', () => {
    const dir = tempMigrationsDir({ '007_old.sql': 'SELECT 1;', 'README.md': '# notes' });
    expect(readMigrations(dir).map((m) => [m.file, m.downPath])).toEqual([['007_old.sql', null]]);
  });
});

describe('rollback', () => {
  it('applies fixtures, rolls back one step, then back to a number', async () => {
    expect(await runMigrations({ dir: FIXTURES, log: quiet })).toEqual([
      '901_fixture_widgets.sql',
      '902_fixture_widget_name.sql',
    ]);
    expect(await fixtureColumns()).toEqual(['id', 'name']);

    expect(await rollbackMigrations({ dir: FIXTURES, log: quiet })).toEqual([
      '902_fixture_widget_name.sql',
    ]);
    expect(await fixtureColumns()).toEqual(['id']);
    expect(await appliedVersions()).toContain('901_fixture_widgets.sql');
    expect(await appliedVersions()).not.toContain('902_fixture_widget_name.sql');

    // Applying again picks up only what was rolled back.
    expect(await runMigrations({ dir: FIXTURES, log: quiet })).toEqual([
      '902_fixture_widget_name.sql',
    ]);

    expect(await rollbackMigrations({ dir: FIXTURES, to: 900, log: quiet })).toEqual([
      '902_fixture_widget_name.sql',
      '901_fixture_widgets.sql',
    ]);
    expect(await fixtureColumns()).toEqual([]);
    expect((await appliedVersions()).filter((v) => v.startsWith('9'))).toEqual([]);
  });

  it('refuses, and changes nothing, when any target has no down file', async () => {
    await runMigrations({ dir: FIXTURES, log: quiet });
    const before = await appliedVersions();
    // --to 0 would also take 001-007, which cannot be rolled back.
    await expect(rollbackMigrations({ dir: FIXTURES, to: 0, log: quiet })).rejects.toThrow(
      /Cannot roll back 007_session_management\.sql: it has no down migration/,
    );
    expect(await appliedVersions()).toEqual(before);
    expect(await fixtureColumns()).toEqual(['id', 'name']);
    await rollbackMigrations({ dir: FIXTURES, to: 900, log: quiet });
  });

  it('cannot roll back the migrations before 008', async () => {
    const before = await appliedVersions();
    await expect(rollbackMigrations({ to: FIRST_REVERSIBLE - 2, log: quiet })).rejects.toThrow(
      /007_session_management\.sql: it has no down migration/,
    );
    expect(await appliedVersions()).toEqual(before);
  });

  it('with nothing newer than the target, does nothing', async () => {
    expect(await rollbackMigrations({ to: 999, log: quiet })).toEqual([]);
  });

  it('validates its options', async () => {
    await expect(rollbackMigrations({ steps: 0, log: quiet })).rejects.toThrow(/--steps/);
    await expect(rollbackMigrations({ to: Number.NaN, log: quiet })).rejects.toThrow(/--to/);
  });

  it('needs --confirm in production', () => {
    expect(() => assertRollbackAllowed('production', false)).toThrow(/--confirm/);
    expect(() => assertRollbackAllowed('production', true)).not.toThrow();
    expect(() => assertRollbackAllowed('development', false)).not.toThrow();
  });

  it('parses the command line', () => {
    expect(parseRollbackArgs(['--down'])).toEqual({ steps: 1, to: null, confirm: false });
    expect(parseRollbackArgs(['--down', '--steps', '3'])).toEqual({
      steps: 3,
      to: null,
      confirm: false,
    });
    expect(parseRollbackArgs(['--down', '--to', '008', '--confirm'])).toEqual({
      steps: 1,
      to: 8,
      confirm: true,
    });
  });
});

describe('every reversible migration', () => {
  it('rolls back and re-applies to the same schema (up → down → up)', async () => {
    const reversible = readMigrations().filter((m) => m.number >= FIRST_REVERSIBLE);
    const before = await schemaSnapshot();

    const rolledBack = await rollbackMigrations({ to: FIRST_REVERSIBLE - 1, log: quiet });
    expect(rolledBack).toEqual(reversible.map((m) => m.file).reverse());
    const reapplied = await runMigrations({ log: quiet });
    expect(reapplied).toEqual(reversible.map((m) => m.file));

    expect(await schemaSnapshot()).toEqual(before);
    // Down files may drop catalog rows; seeds are idempotent, so put them back.
    await runSeeds({ log: quiet, exclude: ['002_demo_users.js'] });
  });
});
