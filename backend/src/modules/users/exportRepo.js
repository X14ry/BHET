'use strict';

/** Read-only queries for "export my data". Every query is scoped to the one user. */
const { pool } = require('../../config/db');

async function query(sql, params, db) {
  const [rows] = await db.query(sql, params);
  return rows;
}

async function collect(userId, db = pool) {
  const [
    profile,
    interests,
    photos,
    preferences,
    trustedContacts,
    deviceTokens,
    interactions,
    connections,
    messages,
    meetups,
    blocks,
    reports,
    audit,
    verification,
  ] = await Promise.all([
    query(
      `SELECT p.display_name, p.gender, p.bio, p.intention, p.show_area, p.profile_complete,
              a.name AS area_name, a.city AS area_city
       FROM profiles p LEFT JOIN areas a ON a.id = p.area_id WHERE p.user_id = ?`,
      [userId],
      db,
    ),
    query(
      `SELECT i.name, i.category FROM user_interests ui JOIN interests i ON i.id = ui.interest_id
       WHERE ui.user_id = ? ORDER BY i.name`,
      [userId],
      db,
    ),
    query(
      'SELECT id, url, position, created_at FROM photos WHERE user_id = ? ORDER BY position',
      [userId],
      db,
    ),
    query(
      `SELECT intention_filter, age_min, age_max, max_distance_km, show_gender, updated_at
       FROM discovery_preferences WHERE user_id = ?`,
      [userId],
      db,
    ),
    query(
      'SELECT name, phone, email, created_at FROM trusted_contacts WHERE user_id = ? ORDER BY id',
      [userId],
      db,
    ),
    // The FCM token itself is left out: it is an install credential, not personal data.
    query(
      'SELECT platform, created_at, updated_at FROM device_tokens WHERE user_id = ?',
      [userId],
      db,
    ),
    query(
      'SELECT to_user_id, type, created_at FROM interactions WHERE from_user_id = ? ORDER BY id',
      [userId],
      db,
    ),
    query(
      `SELECT c.id, c.intention, c.status, c.created_at,
              IF(c.user_a_id = ?, c.user_b_id, c.user_a_id) AS other_id, p.display_name AS other_name
       FROM connections c
       LEFT JOIN profiles p ON p.user_id = IF(c.user_a_id = ?, c.user_b_id, c.user_a_id)
       WHERE c.user_a_id = ? OR c.user_b_id = ? ORDER BY c.id`,
      [userId, userId, userId, userId],
      db,
    ),
    query(
      `SELECT m.id, m.connection_id, m.sender_id, m.body, m.created_at, m.read_at
       FROM messages m JOIN connections c ON c.id = m.connection_id
       WHERE c.user_a_id = ? OR c.user_b_id = ? ORDER BY m.id`,
      [userId, userId],
      db,
    ),
    query(
      `SELECT mp.id, mp.connection_id, mp.proposed_by, mp.scheduled_at, mp.note, mp.status, mp.created_at,
              v.name AS venue_name, a.name AS area_name, a.city AS area_city
       FROM meetup_plans mp
       JOIN connections c ON c.id = mp.connection_id
       JOIN venues v ON v.id = mp.venue_id JOIN areas a ON a.id = v.area_id
       WHERE c.user_a_id = ? OR c.user_b_id = ? ORDER BY mp.id`,
      [userId, userId],
      db,
    ),
    query(
      'SELECT blocked_id, created_at FROM blocks WHERE blocker_id = ? ORDER BY created_at',
      [userId],
      db,
    ),
    // Reports *filed by* this user. Reports *about* them are left out to protect reporters.
    query(
      `SELECT id, reported_id, connection_id, reason, details, status, created_at
       FROM reports WHERE reporter_id = ? ORDER BY id`,
      [userId],
      db,
    ),
    query(
      'SELECT action, entity, entity_id, created_at FROM audit_log WHERE actor_id = ? ORDER BY id',
      [userId],
      db,
    ),
    query(
      `SELECT status, selfie_done_at, id_document_done_at, submitted_at, reviewed_at
       FROM identity_verifications WHERE user_id = ?`,
      [userId],
      db,
    ),
  ]);
  return {
    profile: profile[0] || null,
    interests,
    photos,
    preferences: preferences[0] || null,
    trustedContacts,
    deviceTokens,
    interactions,
    connections,
    messages,
    meetups,
    blocks,
    reports,
    audit,
    verification: verification[0] || null,
  };
}

/** Everything needed to clean up after the account row is deleted. */
async function deletionTargets(userId, db = pool) {
  const [photos, connections] = await Promise.all([
    query('SELECT storage_key FROM photos WHERE user_id = ?', [userId], db),
    query(
      `SELECT id, IF(user_a_id = ?, user_b_id, user_a_id) AS other_id FROM connections
       WHERE (user_a_id = ? OR user_b_id = ?) AND status = 'ACTIVE'`,
      [userId, userId, userId],
      db,
    ),
  ]);
  return { photoKeys: photos.map((p) => p.storage_key), activeConnections: connections };
}

async function deleteUser(userId, db) {
  await db.query('DELETE FROM users WHERE id = ?', [userId]);
}

module.exports = { collect, deletionTargets, deleteUser };
