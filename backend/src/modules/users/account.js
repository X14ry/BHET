'use strict';

/**
 * "Export my data" and "Delete my account".
 *
 * Deletion is a HARD delete of the users row in one transaction. Foreign keys
 * cascade to profile, photos (rows), interests, preferences, interactions,
 * connections (so messages and meetup plans), trusted contacts, blocks,
 * refresh tokens, codes and device tokens. Reports and audit rows are KEPT
 * with the user reference set to NULL (anonymised moderation history).
 * After the commit: photo files are deleted, chat partners' apps drop the
 * connection, and the user's sockets are disconnected.
 */
const bcrypt = require('bcrypt');
const { withTransaction } = require('../../config/db');
const logger = require('../../config/logger');
const ApiError = require('../../utils/ApiError');
const { AUDIT_ACTIONS, logAudit } = require('../../utils/audit');
const { getStorage, publicUrl } = require('../../services/storage');
const hub = require('../../sockets/hub');
const usersRepo = require('./repo');
const { toAccountDto } = require('./service');
const exportRepo = require('./exportRepo');
const verification = require('../verification/service');
const notificationFeed = require('../notifications/feed');
const bookings = require('../activities/bookings');
const availability = require('../activities/availability');
const payments = require('../payments/service');

const EXPORT_FORMAT = 'bhet-export-v1';

async function exportData(userId) {
  const user = await usersRepo.findById(userId);
  if (!user) throw ApiError.unauthorized('Account not found');
  const d = await exportRepo.collect(userId);
  return {
    format: EXPORT_FORMAT,
    exportedAt: new Date().toISOString(),
    account: toAccountDto(user),
    profile: d.profile && {
      displayName: d.profile.display_name,
      gender: d.profile.gender,
      bio: d.profile.bio,
      intention: d.profile.intention,
      area: d.profile.area_city ? { name: d.profile.area_name, city: d.profile.area_city } : null,
      showArea: Boolean(d.profile.show_area),
      profileComplete: Boolean(d.profile.profile_complete),
    },
    interests: d.interests,
    photos: d.photos.map((p) => ({
      id: p.id,
      url: publicUrl(p.url),
      position: p.position,
      createdAt: p.created_at,
    })),
    preferences: d.preferences && {
      intentionFilter: d.preferences.intention_filter,
      ageMin: d.preferences.age_min,
      ageMax: d.preferences.age_max,
      maxDistanceKm: d.preferences.max_distance_km,
      showGender: d.preferences.show_gender,
      updatedAt: d.preferences.updated_at,
    },
    trustedContacts: d.trustedContacts.map((c) => ({
      name: c.name,
      phone: c.phone,
      email: c.email,
      createdAt: c.created_at,
    })),
    devices: d.deviceTokens.map((t) => ({
      platform: t.platform,
      registeredAt: t.created_at,
      updatedAt: t.updated_at,
    })),
    interactions: d.interactions.map((i) => ({
      toUserId: i.to_user_id,
      type: i.type,
      createdAt: i.created_at,
    })),
    connections: d.connections.map((c) => ({
      id: c.id,
      otherUserId: c.other_id,
      otherDisplayName: c.other_name,
      intention: c.intention,
      status: c.status,
      createdAt: c.created_at,
    })),
    messages: d.messages.map((m) => ({
      id: m.id,
      connectionId: m.connection_id,
      fromMe: m.sender_id === userId,
      body: m.body,
      createdAt: m.created_at,
      readAt: m.read_at,
    })),
    meetups: d.meetups.map((m) => ({
      id: m.id,
      connectionId: m.connection_id,
      proposedByMe: m.proposed_by === userId,
      venue: { name: m.venue_name, area: m.area_name, city: m.area_city },
      scheduledAt: m.scheduled_at,
      note: m.note,
      status: m.status,
      createdAt: m.created_at,
    })),
    blockedUsers: d.blocks.map((b) => ({ userId: b.blocked_id, blockedAt: b.created_at })),
    reportsFiled: d.reports.map((r) => ({
      id: r.id,
      reportedUserId: r.reported_id,
      connectionId: r.connection_id,
      reason: r.reason,
      details: r.details,
      status: r.status,
      createdAt: r.created_at,
    })),
    safetyActions: d.audit.map((a) => ({
      action: a.action,
      entity: a.entity,
      entityId: a.entity_id,
      createdAt: a.created_at,
    })),
    identityVerification: verification.toDto(d.verification),
    notifications: await notificationFeed.forExport(userId),
    bookings: await bookings.forExport(userId),
    availability: (await availability.get(userId)).slots,
    ...(await payments.forExport(userId)),
  };
}

async function deleteAccount(userId, { password }) {
  const user = await usersRepo.findById(userId);
  if (!user) throw ApiError.unauthorized('Account not found');
  if (!(await bcrypt.compare(password, user.password_hash))) {
    throw ApiError.badRequest('Password is incorrect', 'WRONG_PASSWORD');
  }

  const { photoKeys, activeConnections } = await withTransaction(async (db) => {
    const targets = await exportRepo.deletionTargets(userId, db);
    // Logged first; actor_id becomes NULL when the users row goes.
    await logAudit(
      { actorId: userId, action: AUDIT_ACTIONS.DELETE_ACCOUNT, entity: 'user', entityId: userId },
      db,
    );
    await exportRepo.deleteUser(userId, db);
    return targets;
  });

  const storage = getStorage();
  await Promise.all(
    photoKeys.map((key) =>
      storage.remove(key).catch((err) => {
        logger.error({ err, key }, 'Could not delete a photo file of a deleted account');
      }),
    ),
  );
  for (const { id, other_id: otherId } of activeConnections) {
    hub.emitToUsers([otherId], 'connection:removed', { connectionId: id, reason: 'UNMATCHED' });
    hub.closeConnectionRoom(id);
  }
  hub.disconnectUser(userId);
}

module.exports = { EXPORT_FORMAT, exportData, deleteAccount };
