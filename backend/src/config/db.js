'use strict';

const mysql = require('mysql2/promise');
const { env } = require('./env');
const logger = require('./logger');

/**
 * Shared connection pool. All timestamps are stored and read as UTC:
 * - `timezone: 'Z'` makes mysql2 convert JS Dates to/from UTC,
 * - each new session runs `SET time_zone = '+00:00'` so CURRENT_TIMESTAMP is UTC too.
 */
const pool = mysql.createPool({
  host: env.DB_HOST,
  port: env.DB_PORT,
  user: env.DB_USER,
  password: env.DB_PASSWORD,
  database: env.DB_NAME,
  connectionLimit: env.DB_CONNECTION_LIMIT,
  waitForConnections: true,
  queueLimit: 0,
  charset: 'UTF8MB4_UNICODE_CI',
  timezone: 'Z',
  // DATE columns (date_of_birth) come back as "YYYY-MM-DD" strings: a birthday is a calendar date, not an instant.
  dateStrings: ['DATE'],
  supportBigNumbers: true,
  bigNumberStrings: false,
  decimalNumbers: true,
});

pool.on('connection', (connection) => {
  connection.query("SET time_zone = '+00:00'", (err) => {
    if (err) logger.error({ err }, 'Failed to set session time zone');
  });
});

/** Returns true when the database answers a trivial query within 2 seconds. */
async function pingDb() {
  try {
    await pool.query({ sql: 'SELECT 1', timeout: 2000 });
    return true;
  } catch (err) {
    logger.warn({ code: err.code }, 'Database ping failed');
    return false;
  }
}

const ISOLATION_LEVELS = new Set(['READ COMMITTED', 'REPEATABLE READ']);

/**
 * Runs `work(connection)` inside a transaction. Commits on success, rolls back
 * and rethrows on any error. Always releases the connection.
 *
 * `isolation: 'READ COMMITTED'` is for transactions that serialise on explicit
 * row locks and then check for rows that may not exist yet: under the default
 * REPEATABLE READ such checks take gap locks, which make unrelated
 * transactions deadlock on their INSERTs.
 */
async function withTransaction(work, { isolation } = {}) {
  if (isolation && !ISOLATION_LEVELS.has(isolation)) {
    throw new Error(`Unsupported isolation level: ${isolation}`);
  }
  const connection = await pool.getConnection();
  try {
    // Applies to the next transaction on this connection only.
    if (isolation) await connection.query(`SET TRANSACTION ISOLATION LEVEL ${isolation}`);
    await connection.beginTransaction();
    const result = await work(connection);
    await connection.commit();
    return result;
  } catch (err) {
    try {
      await connection.rollback();
    } catch (rollbackErr) {
      logger.error({ err: rollbackErr }, 'Transaction rollback failed');
    }
    throw err;
  } finally {
    connection.release();
  }
}

async function closePool() {
  await pool.end();
}

module.exports = { pool, pingDb, withTransaction, closePool };
