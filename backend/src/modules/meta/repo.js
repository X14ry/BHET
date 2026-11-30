'use strict';

const { pool } = require('../../config/db');

async function listInterests(db = pool) {
  const [rows] = await db.query('SELECT id, name, category FROM interests ORDER BY category, name');
  return rows;
}

/** Area centroids (latitude/longitude) are deliberately not selected: they stay server-side. */
async function listAreas(db = pool) {
  const [rows] = await db.query('SELECT id, name, city FROM areas ORDER BY city, name');
  return rows;
}

async function listReportReasons(db = pool) {
  const [rows] = await db.query('SELECT code, label FROM report_reasons ORDER BY sort_order');
  return rows;
}

/** ORDER BY RAND() is fine for a 20-row catalog. */
async function randomIcebreakers(count, db = pool) {
  const [rows] = await db.query('SELECT id, text FROM icebreakers ORDER BY RAND() LIMIT ?', [
    count,
  ]);
  return rows;
}

async function findAreaById(id, db = pool) {
  const [rows] = await db.query('SELECT id, name, city FROM areas WHERE id = ?', [id]);
  return rows[0] || null;
}

/** Returns the subset of `ids` that exist in the interests catalog. */
async function findExistingInterestIds(ids, db = pool) {
  if (ids.length === 0) return [];
  const [rows] = await db.query('SELECT id FROM interests WHERE id IN (?)', [ids]);
  return rows.map((row) => row.id);
}

module.exports = {
  listInterests,
  listAreas,
  listReportReasons,
  randomIcebreakers,
  findAreaById,
  findExistingInterestIds,
};
