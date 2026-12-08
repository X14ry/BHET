'use strict';

/**
 * Activities: curated group events at public venues (docs/API.md ->
 * Activities). Sessions come from weekly schedules (see sessions.js); a
 * session's spots are its capacity minus CONFIRMED bookings and live
 * PENDING_PAYMENT holds.
 */
const { pool } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { nepalDate, partOfDay } = require('../../utils/nepalTime');
const { publicUrl } = require('../../services/storage');
const { upcomingSessions } = require('./sessions');

const CATEGORIES = Object.freeze(['OUTDOORS', 'FOOD', 'GAMES', 'CULTURE', 'SPORTS']);

/** Bookings that take a place (used by every capacity check). */
const TAKES_A_PLACE = `(b.status = 'CONFIRMED'
  OR (b.status = 'PENDING_PAYMENT' AND b.hold_expires_at > CURRENT_TIMESTAMP(3)))`;

async function loadActivities({ id, category } = {}, db = pool) {
  const where = ['a.is_active = 1'];
  const params = [];
  if (id) {
    where.push('a.id = ?');
    params.push(id);
  }
  if (category) {
    where.push('a.category = ?');
    params.push(category);
  }
  const [rows] = await db.query(
    `SELECT a.id, a.title, a.summary, a.description, a.category, a.host_name, a.price_npr,
            a.capacity, a.duration_minutes, a.image_key,
            v.id AS venue_id, v.name AS venue_name, v.category AS venue_category,
            v.public_note AS venue_note, v.latitude, v.longitude,
            ar.name AS area_name, ar.city AS area_city
     FROM activities a
     JOIN venues v ON v.id = a.venue_id
     JOIN areas ar ON ar.id = v.area_id
     WHERE ${where.join(' AND ')}
     ORDER BY a.id`,
    params,
  );
  return rows;
}

async function schedulesFor(ids, db = pool) {
  if (ids.length === 0) return new Map();
  const [rows] = await db.query(
    `SELECT activity_id, weekday, TIME_FORMAT(start_time, '%H:%i:%s') AS start_time
     FROM activity_schedules WHERE activity_id IN (?)`,
    [ids],
  );
  const map = new Map(ids.map((id) => [id, []]));
  for (const r of rows) map.get(r.activity_id).push(r);
  return map;
}

/** "activityId:startMs" keys of cancelled sessions from now on (moderators cancel them). */
async function cancelledSessions(ids, db = pool) {
  if (ids.length === 0) return new Set();
  const [rows] = await db.query(
    `SELECT activity_id, starts_at FROM activity_session_cancellations
     WHERE activity_id IN (?) AND starts_at >= CURRENT_TIMESTAMP(3)`,
    [ids],
  );
  return new Set(rows.map((r) => `${r.activity_id}:${r.starts_at.getTime()}`));
}

/** Map "activityId:startMs" -> places taken, for sessions from now on. */
async function takenPlaces(ids, db = pool) {
  if (ids.length === 0) return new Map();
  const [rows] = await db.query(
    `SELECT b.activity_id, b.starts_at, COUNT(*) AS taken
     FROM bookings b
     WHERE b.activity_id IN (?) AND b.starts_at >= CURRENT_TIMESTAMP(3) AND ${TAKES_A_PLACE}
     GROUP BY b.activity_id, b.starts_at`,
    [ids],
  );
  return new Map(rows.map((r) => [`${r.activity_id}:${r.starts_at.getTime()}`, r.taken]));
}

/** "YYYY-MM-DD:PART" keys of the user's free slots from today on. */
async function availabilityKeys(userId, db = pool) {
  const [rows] = await db.query(
    `SELECT DATE_FORMAT(day, '%Y-%m-%d') AS day, part
     FROM user_availability WHERE user_id = ? AND day >= ?`,
    [userId, nepalDate(new Date())],
  );
  return new Set(rows.map((r) => `${r.day}:${r.part}`));
}

const fitsKey = (date) => `${nepalDate(date)}:${partOfDay(date)}`;

function sessionsOf(row, schedules, taken, free, cancelled) {
  return upcomingSessions(schedules.get(row.id) ?? [])
    .filter((startsAt) => !cancelled.has(`${row.id}:${startsAt.getTime()}`))
    .map((startsAt) => ({
      startsAt,
      spotsLeft: Math.max(0, row.capacity - (taken.get(`${row.id}:${startsAt.getTime()}`) ?? 0)),
      fitsMyTime: free.has(fitsKey(startsAt)),
    }));
}

function venueDto(row, { detailed = false } = {}) {
  return {
    id: row.venue_id,
    name: row.venue_name,
    category: row.venue_category,
    area: row.area_name,
    city: row.area_city,
    ...(detailed && {
      publicNote: row.venue_note,
      latitude: row.latitude === null ? null : Number(row.latitude),
      longitude: row.longitude === null ? null : Number(row.longitude),
    }),
  };
}

function summaryDto(row, sessions, goingCount) {
  const next = sessions.find((s) => s.spotsLeft > 0) ?? sessions[0] ?? null;
  return {
    id: row.id,
    title: row.title,
    summary: row.summary,
    category: row.category,
    hostName: row.host_name,
    priceNpr: row.price_npr,
    capacity: row.capacity,
    durationMinutes: row.duration_minutes,
    imageKey: row.image_key,
    venue: venueDto(row),
    nextSession: next && { startsAt: next.startsAt, spotsLeft: next.spotsLeft },
    goingCount,
    fitsMyTime: sessions.some((s) => s.fitsMyTime),
  };
}

function goingCounts(taken) {
  const counts = new Map();
  for (const [key, n] of taken) {
    const id = Number(key.split(':')[0]);
    counts.set(id, (counts.get(id) ?? 0) + n);
  }
  return counts;
}

/** GET /activities?category=&fitsMyTime=true */
async function list(userId, { category, fitsMyTime } = {}) {
  const rows = await loadActivities({ category });
  const ids = rows.map((r) => r.id);
  const [schedules, taken, free, cancelled] = await Promise.all([
    schedulesFor(ids),
    takenPlaces(ids),
    availabilityKeys(userId),
    cancelledSessions(ids),
  ]);
  const going = goingCounts(taken);
  const items = rows.map((row) =>
    summaryDto(row, sessionsOf(row, schedules, taken, free, cancelled), going.get(row.id) ?? 0),
  );
  return fitsMyTime ? items.filter((a) => a.fitsMyTime) : items;
}

/** Your active connections who have a place in an upcoming session. */
async function connectionsGoing(userId, activityId) {
  const [rows] = await pool.query(
    `SELECT DISTINCT o.id AS user_id, p.display_name,
            (SELECT ph.url FROM photos ph WHERE ph.user_id = o.id ORDER BY ph.position LIMIT 1) AS photo_url
     FROM bookings b
     JOIN users o ON o.id = b.user_id AND o.status = 'ACTIVE'
     JOIN profiles p ON p.user_id = o.id
     JOIN connections c ON c.status = 'ACTIVE'
       AND ((c.user_a_id = ? AND c.user_b_id = o.id) OR (c.user_b_id = ? AND c.user_a_id = o.id))
     WHERE b.activity_id = ? AND b.starts_at >= CURRENT_TIMESTAMP(3) AND ${TAKES_A_PLACE}`,
    [userId, userId, activityId],
  );
  return rows.map((r) => ({
    userId: r.user_id,
    displayName: r.display_name,
    photoUrl: r.photo_url ? publicUrl(r.photo_url) : null,
  }));
}

/** GET /activities/:id */
async function get(userId, activityId) {
  const [row] = await loadActivities({ id: activityId });
  if (!row) throw ApiError.notFound('Activity not found', 'ACTIVITY_NOT_FOUND');
  const [schedules, taken, free, cancelled, connections, mine] = await Promise.all([
    schedulesFor([row.id]),
    takenPlaces([row.id]),
    availabilityKeys(userId),
    cancelledSessions([row.id]),
    connectionsGoing(userId, row.id),
    pool.query(
      `SELECT b.id, b.reference, b.starts_at, b.status FROM bookings b
       WHERE b.user_id = ? AND b.activity_id = ? AND b.starts_at >= CURRENT_TIMESTAMP(3)
         AND ${TAKES_A_PLACE}
       ORDER BY b.starts_at`,
      [userId, row.id],
    ),
  ]);
  const sessions = sessionsOf(row, schedules, taken, free, cancelled);
  return {
    ...summaryDto(row, sessions, goingCounts(taken).get(row.id) ?? 0),
    description: row.description,
    venue: venueDto(row, { detailed: true }),
    sessions,
    connectionsGoing: connections,
    myBookings: mine[0].map((b) => ({
      id: b.id,
      reference: b.reference,
      startsAt: b.starts_at,
      status: b.status,
    })),
  };
}

/**
 * Inside a booking transaction: locks the activity (so capacity checks run
 * one at a time) and returns it with the given session's places left, or
 * throws when the session is not bookable.
 */
async function lockSession(activityId, startsAt, db) {
  const [locked] = await db.query(
    'SELECT id FROM activities WHERE id = ? AND is_active = 1 FOR UPDATE',
    [activityId],
  );
  if (!locked[0]) throw ApiError.notFound('Activity not found', 'ACTIVITY_NOT_FOUND');
  const [row] = await loadActivities({ id: activityId }, db);
  const schedules = await schedulesFor([row.id], db);
  const session = upcomingSessions(schedules.get(row.id)).find(
    (s) => s.getTime() === startsAt.getTime(),
  );
  if (!session) {
    throw ApiError.unprocessable(
      'That time is not one of the bookable sessions',
      'INVALID_SESSION',
    );
  }
  if ((await cancelledSessions([row.id], db)).has(`${row.id}:${session.getTime()}`)) {
    throw ApiError.conflict('This session was cancelled', 'SESSION_CANCELLED');
  }
  const [counts] = await db.query(
    `SELECT COUNT(*) AS taken FROM bookings b
     WHERE b.activity_id = ? AND b.starts_at = ? AND ${TAKES_A_PLACE}`,
    [row.id, session],
  );
  return { activity: row, spotsLeft: row.capacity - counts[0].taken };
}

module.exports = { CATEGORIES, TAKES_A_PLACE, list, get, lockSession, loadActivities };
