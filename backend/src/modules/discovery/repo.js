'use strict';

/**
 * Discovery candidate query. Index plan: see docs/API.md ("Discovery index plan").
 *
 * Rules (all must hold):
 *   - not the viewer; ACTIVE and email-verified; profile complete
 *   - no block in either direction
 *   - the viewer has not interacted with them (LIKE, PASS or HIDE), they have
 *     not hidden the viewer, and the pair has no connection in any state
 *   - mutual filters: each side's intention filter, age range, "show me"
 *     gender list and max distance accept the other side
 * Order: shared interests DESC, recent activity DESC, user id DESC (keyset cursor).
 */
const { pool } = require('../../config/db');
const { haversineSql } = require('../../utils/geo');

/** Collects positional parameters in the order their "?" placeholders appear. */
function paramCollector() {
  const values = [];
  const add = (value) => {
    values.push(value);
    return '?';
  };
  return { values, add };
}

/**
 * @param viewer  { id, intention, gender, age, areaId }
 * @param prefs   { intentionFilter, ageMin, ageMax, maxDistanceKm, showGender }
 * @param page    { limit, cursor: { shared, activity: Date, id } | null }
 */
async function findCandidates(viewer, prefs, { limit, cursor }, db = pool) {
  const { values, add } = paramCollector();

  const inner = `
    SELECT
      u.id AS user_id,
      p.display_name, p.intention, p.gender, p.bio, p.show_area,
      a.name AS area_name, a.city AS area_city,
      TIMESTAMPDIFF(YEAR, u.date_of_birth, UTC_DATE()) AS age,
      COALESCE(u.last_active_at, u.created_at) AS activity,
      (SELECT COUNT(*) FROM user_interests ui
         JOIN user_interests vi ON vi.interest_id = ui.interest_id AND vi.user_id = ${add(viewer.id)}
       WHERE ui.user_id = u.id) AS shared_count,
      ${haversineSql('va', 'a')} AS distance_km,
      COALESCE(pc.intention_filter, p.intention) AS their_intention_filter,
      COALESCE(pc.age_min, 18) AS their_age_min,
      COALESCE(pc.age_max, 99) AS their_age_max,
      pc.max_distance_km AS their_max_distance_km,
      pc.show_gender AS their_show_gender
    FROM users u
    JOIN profiles p ON p.user_id = u.id AND p.profile_complete = 1
    JOIN areas a ON a.id = p.area_id
    JOIN areas va ON va.id = ${add(viewer.areaId)}
    LEFT JOIN discovery_preferences pc ON pc.user_id = u.id
    WHERE u.id <> ${add(viewer.id)}
      AND u.status = 'ACTIVE'
      AND u.email_verified = 1
      AND NOT EXISTS (SELECT 1 FROM blocks b WHERE b.blocker_id = ${add(viewer.id)} AND b.blocked_id = u.id)
      AND NOT EXISTS (SELECT 1 FROM blocks b WHERE b.blocker_id = u.id AND b.blocked_id = ${add(viewer.id)})
      AND NOT EXISTS (SELECT 1 FROM interactions i WHERE i.from_user_id = ${add(viewer.id)} AND i.to_user_id = u.id)
      AND NOT EXISTS (
        SELECT 1 FROM interactions i
        WHERE i.from_user_id = u.id AND i.to_user_id = ${add(viewer.id)} AND i.type = 'HIDE')
      AND NOT EXISTS (
        SELECT 1 FROM connections c
        WHERE c.user_a_id = LEAST(${add(viewer.id)}, u.id) AND c.user_b_id = GREATEST(${add(viewer.id)}, u.id))`;

  const outer = [];
  // The viewer's filters on the candidate
  if (prefs.intentionFilter !== 'ANY') outer.push(`c.intention = ${add(prefs.intentionFilter)}`);
  outer.push(`c.age BETWEEN ${add(prefs.ageMin)} AND ${add(prefs.ageMax)}`);
  if (prefs.showGender) outer.push(`c.gender IN (${add(prefs.showGender)})`);
  if (prefs.maxDistanceKm !== null) outer.push(`c.distance_km <= ${add(prefs.maxDistanceKm)}`);
  // The candidate's filters on the viewer
  outer.push(`c.their_intention_filter IN ('ANY', ${add(viewer.intention)})`);
  outer.push(`${add(viewer.age)} BETWEEN c.their_age_min AND c.their_age_max`);
  outer.push(
    `(c.their_show_gender IS NULL OR JSON_CONTAINS(c.their_show_gender, JSON_QUOTE(${add(viewer.gender)})))`,
  );
  outer.push('(c.their_max_distance_km IS NULL OR c.distance_km <= c.their_max_distance_km)');
  // Keyset pagination
  if (cursor) {
    outer.push(`(
      c.shared_count < ${add(cursor.shared)}
      OR (c.shared_count = ${add(cursor.shared)} AND c.activity < ${add(cursor.activity)})
      OR (c.shared_count = ${add(cursor.shared)} AND c.activity = ${add(cursor.activity)} AND c.user_id < ${add(cursor.id)})
    )`);
  }

  const sql = `
    SELECT * FROM (${inner}) c
    WHERE ${outer.join('\n      AND ')}
    ORDER BY c.shared_count DESC, c.activity DESC, c.user_id DESC
    LIMIT ${add(limit)}`;

  const [rows] = await db.query(sql, values);
  return rows;
}

/** Interests the viewer shares with each of `userIds`: Map(userId -> [{ id, name }]). */
async function sharedInterests(viewerId, userIds, db = pool) {
  const result = new Map(userIds.map((id) => [id, []]));
  if (userIds.length === 0) return result;
  const [rows] = await db.query(
    `SELECT ui.user_id, i.id, i.name FROM user_interests ui
     JOIN user_interests vi ON vi.interest_id = ui.interest_id AND vi.user_id = ?
     JOIN interests i ON i.id = ui.interest_id
     WHERE ui.user_id IN (?)
     ORDER BY i.name`,
    [viewerId, userIds],
  );
  for (const row of rows) result.get(row.user_id).push({ id: row.id, name: row.name });
  return result;
}

async function photosOf(userIds, db = pool) {
  if (userIds.length === 0) return [];
  const [rows] = await db.query(
    'SELECT user_id, id, url, position FROM photos WHERE user_id IN (?) ORDER BY user_id, position',
    [userIds],
  );
  return rows;
}

module.exports = { findCandidates, sharedInterests, photosOf };
