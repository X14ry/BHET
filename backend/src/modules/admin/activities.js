'use strict';

/**
 * Activity management for the admin panel (docs/API.md -> Admin ->
 * Activities): create, edit, deactivate and delete the activities people
 * book, with their weekly schedules (Nepal time).
 *
 * Places people already hold are protected. Every edit locks the activity row,
 * the same lock a booking takes, so these checks and new bookings run one at a
 * time:
 * - capacity can't drop below the places taken in any upcoming session;
 * - a weekly time can't be removed while an upcoming session at that time has
 *   places taken;
 * - an activity that was ever booked can't be deleted (payments and refunds
 *   point at it), only deactivated. Deactivating stops new bookings; places
 *   already booked keep their session.
 */
const { pool, withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { AUDIT_ACTIONS, logAudit } = require('../../utils/audit');
const { nepalWeekday, nepalClock, nepalDate } = require('../../utils/nepalTime');
const { TAKES_A_PLACE } = require('../activities/service');

const WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/** API field -> column, for the fields stored on the activities row. */
const COLUMNS = Object.freeze({
  title: 'title',
  summary: 'summary',
  description: 'description',
  category: 'category',
  hostName: 'host_name',
  venueId: 'venue_id',
  priceNpr: 'price_npr',
  capacity: 'capacity',
  durationMinutes: 'duration_minutes',
  imageKey: 'image_key',
  isActive: 'is_active',
});

const notFound = () => ApiError.notFound('Activity not found', 'ACTIVITY_NOT_FOUND');

async function loadRows({ id, status, category } = {}, db = pool) {
  const where = [];
  const params = [];
  if (id) {
    where.push('a.id = ?');
    params.push(id);
  }
  if (status) where.push(status === 'ACTIVE' ? 'a.is_active = 1' : 'a.is_active = 0');
  if (category) {
    where.push('a.category = ?');
    params.push(category);
  }
  const [rows] = await db.query(
    `SELECT a.id, a.title, a.summary, a.description, a.category, a.host_name, a.price_npr,
            a.capacity, a.duration_minutes, a.image_key, a.is_active, a.created_at, a.updated_at,
            v.id AS venue_id, v.name AS venue_name, v.is_active AS venue_active,
            ar.name AS area_name, ar.city AS area_city,
            (SELECT COUNT(*) FROM bookings b
             WHERE b.activity_id = a.id AND b.starts_at >= CURRENT_TIMESTAMP(3)
               AND ${TAKES_A_PLACE}) AS upcoming_places,
            (SELECT COUNT(*) FROM bookings b WHERE b.activity_id = a.id) AS total_bookings
     FROM activities a
     JOIN venues v ON v.id = a.venue_id
     JOIN areas ar ON ar.id = v.area_id
     ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
     ORDER BY a.is_active DESC, a.title ASC`,
    params,
  );
  return rows;
}

async function loadSchedules(ids, db = pool) {
  const map = new Map(ids.map((id) => [id, []]));
  if (ids.length === 0) return map;
  const [rows] = await db.query(
    `SELECT activity_id, weekday, TIME_FORMAT(start_time, '%H:%i') AS start_time
     FROM activity_schedules WHERE activity_id IN (?)
     ORDER BY weekday, start_time`,
    [ids],
  );
  for (const r of rows)
    map.get(r.activity_id).push({ weekday: r.weekday, startTime: r.start_time });
  return map;
}

function toDto(row, schedules) {
  const totalBookings = Number(row.total_bookings);
  return {
    id: row.id,
    title: row.title,
    summary: row.summary,
    description: row.description,
    category: row.category,
    hostName: row.host_name,
    priceNpr: row.price_npr,
    capacity: row.capacity,
    durationMinutes: row.duration_minutes,
    imageKey: row.image_key,
    isActive: Boolean(row.is_active),
    venue: {
      id: row.venue_id,
      name: row.venue_name,
      area: row.area_name,
      city: row.area_city,
      isActive: Boolean(row.venue_active),
    },
    schedules,
    upcomingPlacesTaken: Number(row.upcoming_places),
    totalBookings,
    canDelete: totalBookings === 0,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

/** GET /admin/activities?status=&category= (active and inactive). */
async function list(filters = {}) {
  const rows = await loadRows(filters);
  const schedules = await loadSchedules(rows.map((r) => r.id));
  return rows.map((row) => toDto(row, schedules.get(row.id)));
}

/** GET /admin/activities/:id */
async function get(id, db = pool) {
  const [row] = await loadRows({ id }, db);
  if (!row) throw notFound();
  const schedules = await loadSchedules([row.id], db);
  return toDto(row, schedules.get(row.id));
}

async function assertVenueBookable(venueId, db) {
  const [rows] = await db.query('SELECT is_active FROM venues WHERE id = ?', [venueId]);
  if (!rows[0] || !rows[0].is_active) {
    throw ApiError.unprocessable('Choose one of the active public venues', 'INVALID_VENUE');
  }
}

const titleTaken = () =>
  ApiError.conflict('Another activity already has this title', 'ACTIVITY_TITLE_TAKEN');

async function replaceSchedules(activityId, slots, db) {
  await db.query('DELETE FROM activity_schedules WHERE activity_id = ?', [activityId]);
  await db.query('INSERT INTO activity_schedules (activity_id, weekday, start_time) VALUES ?', [
    slots.map((s) => [activityId, s.weekday, `${s.startTime}:00`]),
  ]);
}

/** Upcoming sessions with places taken: [{ startsAt, taken }]. */
async function bookedSessions(activityId, db) {
  const [rows] = await db.query(
    `SELECT b.starts_at, COUNT(*) AS taken FROM bookings b
     WHERE b.activity_id = ? AND b.starts_at >= CURRENT_TIMESTAMP(3) AND ${TAKES_A_PLACE}
     GROUP BY b.starts_at ORDER BY b.starts_at`,
    [activityId],
  );
  return rows.map((r) => ({ startsAt: r.starts_at, taken: Number(r.taken) }));
}

const describeSession = (date) =>
  `${WEEKDAYS[nepalWeekday(date) - 1]} ${nepalDate(date)} at ${nepalClock(date)}`;

function assertKeepsBookings({ capacity, schedules }, sessions) {
  if (capacity !== undefined) {
    const fullest = sessions.reduce((max, s) => (s.taken > max.taken ? s : max), { taken: 0 });
    if (capacity < fullest.taken) {
      throw ApiError.conflict(
        `${fullest.taken} places are already taken on ${describeSession(fullest.startsAt)}, ` +
          `so capacity can't go below ${fullest.taken}`,
        'CAPACITY_BELOW_BOOKINGS',
      );
    }
  }
  if (schedules !== undefined) {
    const kept = new Set(schedules.map((s) => `${s.weekday} ${s.startTime}`));
    const orphaned = sessions.filter(
      (s) => !kept.has(`${nepalWeekday(s.startsAt)} ${nepalClock(s.startsAt)}`),
    );
    if (orphaned.length > 0) {
      throw ApiError.conflict(
        `People have booked ${orphaned.map((s) => describeSession(s.startsAt)).join(', ')}. ` +
          'Cancel those sessions first (their places are refunded), or keep those weekly times ' +
          'until the sessions have passed.',
        'SESSION_HAS_BOOKINGS',
      );
    }
  }
}

/** POST /admin/activities */
async function create(adminId, body) {
  const { schedules, ...fields } = body;
  return withTransaction(async (db) => {
    await assertVenueBookable(fields.venueId, db);
    const columns = Object.keys(fields).map((key) => COLUMNS[key]);
    let id;
    try {
      const [result] = await db.query(`INSERT INTO activities (${columns.join(', ')}) VALUES (?)`, [
        Object.values(fields),
      ]);
      id = result.insertId;
    } catch (err) {
      if (err.code === 'ER_DUP_ENTRY') throw titleTaken();
      throw err;
    }
    await replaceSchedules(id, schedules, db);
    await logAudit(
      { actorId: adminId, action: AUDIT_ACTIONS.ACTIVITY_CREATE, entity: 'activity', entityId: id },
      db,
    );
    return get(id, db);
  });
}

/** PATCH /admin/activities/:id */
async function update(adminId, id, body) {
  const { schedules, ...fields } = body;
  return withTransaction(async (db) => {
    const [locked] = await db.query('SELECT id, venue_id FROM activities WHERE id = ? FOR UPDATE', [
      id,
    ]);
    if (!locked[0]) throw notFound();
    if (fields.venueId !== undefined && fields.venueId !== locked[0].venue_id) {
      await assertVenueBookable(fields.venueId, db);
    }
    if (fields.capacity !== undefined || schedules !== undefined) {
      assertKeepsBookings({ capacity: fields.capacity, schedules }, await bookedSessions(id, db));
    }
    const keys = Object.keys(fields);
    if (keys.length > 0) {
      try {
        await db.query(
          `UPDATE activities SET ${keys.map((key) => `${COLUMNS[key]} = ?`).join(', ')} WHERE id = ?`,
          [...Object.values(fields), id],
        );
      } catch (err) {
        if (err.code === 'ER_DUP_ENTRY') throw titleTaken();
        throw err;
      }
    }
    if (schedules !== undefined) await replaceSchedules(id, schedules, db);
    await logAudit(
      { actorId: adminId, action: AUDIT_ACTIONS.ACTIVITY_UPDATE, entity: 'activity', entityId: id },
      db,
    );
    return get(id, db);
  });
}

/** DELETE /admin/activities/:id: only one nobody ever booked. */
async function remove(adminId, id) {
  await withTransaction(async (db) => {
    const [locked] = await db.query('SELECT id FROM activities WHERE id = ? FOR UPDATE', [id]);
    if (!locked[0]) throw notFound();
    const [[{ n }]] = await db.query('SELECT COUNT(*) AS n FROM bookings WHERE activity_id = ?', [
      id,
    ]);
    if (n > 0) {
      throw ApiError.conflict(
        'This activity has bookings, so it is kept for the payment history. Deactivate it instead.',
        'ACTIVITY_HAS_BOOKINGS',
      );
    }
    await db.query('DELETE FROM activities WHERE id = ?', [id]);
    await logAudit(
      { actorId: adminId, action: AUDIT_ACTIONS.ACTIVITY_DELETE, entity: 'activity', entityId: id },
      db,
    );
  });
}

module.exports = { list, get, create, update, remove };
