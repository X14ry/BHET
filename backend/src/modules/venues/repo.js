'use strict';

const { pool } = require('../../config/db');

const VENUE_SELECT = `
  SELECT v.id, v.name, v.category, v.public_note, v.is_active,
         a.id AS area_id, a.name AS area_name, a.city AS area_city
  FROM venues v JOIN areas a ON a.id = v.area_id`;

/** Active venues, optionally filtered. Index: idx_venues_area_category (area_id, category, is_active). */
async function listActive({ areaId, category, city }, db = pool) {
  const where = ['v.is_active = 1'];
  const params = [];
  if (areaId) {
    where.push('v.area_id = ?');
    params.push(areaId);
  }
  if (category) {
    where.push('v.category = ?');
    params.push(category);
  }
  if (city) {
    where.push('a.city = ?');
    params.push(city);
  }
  const [rows] = await db.query(
    `${VENUE_SELECT} WHERE ${where.join(' AND ')} ORDER BY a.city, a.name, v.name`,
    params,
  );
  return rows;
}

async function findById(id, db = pool) {
  const [rows] = await db.query(`${VENUE_SELECT} WHERE v.id = ?`, [id]);
  return rows[0] || null;
}

module.exports = { listActive, findById };
