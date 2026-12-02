'use strict';

/**
 * Connections between two users who liked each other.
 *   ACTIVE     both can see each other, chat and plan meetups
 *   UNMATCHED  either user ended it
 *   BLOCKED    one user blocked the other
 * Ending a connection cancels its open meetup plans.
 * Only ACTIVE connections are visible; any other id answers 404.
 */
const { withTransaction } = require('../../config/db');
const ApiError = require('../../utils/ApiError');
const { AUDIT_ACTIONS, logAudit } = require('../../utils/audit');
const { publicUrl } = require('../../services/storage');
const hub = require('../../sockets/hub');
const discoveryRepo = require('../discovery/repo');
const metaRepo = require('../meta/repo');
const profilesRepo = require('../profiles/repo');
const { areaLabel, toPublicPhoto } = require('../profiles/publicProfile');
const meetupsRepo = require('../meetups/repo');
const notifications = require('../notifications/push');
const feed = require('../notifications/feed');
const repo = require('./repo');

const ICEBREAKER_COUNT = 3;

const notFound = () => ApiError.notFound('Connection not found', 'CONNECTION_NOT_FOUND');

function otherUserSummary(row) {
  return {
    userId: row.other_id,
    displayName: row.display_name,
    age: row.other_age,
    intention: row.other_intention,
    areaLabel: areaLabel(row),
  };
}

function toListItem(row) {
  return {
    id: row.id,
    intention: row.intention,
    status: row.status,
    createdAt: row.created_at,
    otherUser: {
      ...otherUserSummary(row),
      photoUrl: row.photo_url ? publicUrl(row.photo_url) : null,
    },
    lastMessage: row.last_message_id
      ? {
          id: row.last_message_id,
          body: row.last_message_body,
          senderId: row.last_message_sender_id,
          createdAt: row.last_message_created_at,
        }
      : null,
    unreadCount: row.unread_count,
  };
}

async function listConnections(userId) {
  const rows = await repo.listActive(userId);
  return rows.map(toListItem);
}

/**
 * Detail for the chat header and the "It's mutual" screen: the other user's
 * photos, the shared interests and, while nobody has written yet, 3 random
 * icebreakers.
 */
async function getConnection(userId, connectionId) {
  const row = await repo.findForParticipant(connectionId, userId);
  if (!row || row.status !== 'ACTIVE' || row.other_status !== 'ACTIVE') throw notFound();

  const [photos, shared, icebreakers] = await Promise.all([
    profilesRepo.listPhotos(row.other_id),
    discoveryRepo.sharedInterests(userId, [row.other_id]),
    row.message_count === 0 ? metaRepo.randomIcebreakers(ICEBREAKER_COUNT) : [],
  ]);

  return {
    id: row.id,
    intention: row.intention,
    status: row.status,
    createdAt: row.created_at,
    otherUser: { ...otherUserSummary(row), photos: photos.map(toPublicPhoto) },
    sharedInterests: shared.get(row.other_id),
    icebreakers,
  };
}

/**
 * Ends an ACTIVE connection. Idempotent for the two participants; anyone
 * else gets 404 (no hint that the id exists). Audited.
 */
async function unmatch(userId, connectionId, db) {
  const run = async (tx) => {
    const row = await repo.findForParticipant(connectionId, userId, tx);
    if (!row) throw notFound();
    if (row.status !== 'ACTIVE') return null;
    await repo.setStatus(row.id, 'UNMATCHED', tx);
    await meetupsRepo.cancelOpenForConnection(row.id, tx);
    await logAudit(
      { actorId: userId, action: AUDIT_ACTIONS.UNMATCH, entity: 'connection', entityId: row.id },
      tx,
    );
    return { connectionId: row.id, userIds: [userId, row.other_id] };
  };
  // Inside a caller's transaction: the caller announces after its commit.
  if (db) return run(db);
  const removed = await withTransaction(run);
  announceRemoved(removed);
  return removed;
}

/**
 * Ends the pair's connection because `blockerId` blocked `blockedId` (inside
 * the block transaction). Open meetup plans are cancelled. The blocked person
 * is told the connection ended exactly as for an unmatch, so a block is not
 * revealed to them.
 */
async function endForBlock(blockerId, blockedId, db) {
  const connection = await repo.findByPair(blockerId, blockedId, db);
  if (!connection || connection.status === 'BLOCKED') return null;
  await repo.setStatus(connection.id, 'BLOCKED', db);
  await meetupsRepo.cancelOpenForConnection(connection.id, db);
  if (connection.status !== 'ACTIVE') return null; // was already ended; nothing to announce
  return {
    connectionId: connection.id,
    userIds: [blockerId, blockedId],
    reasons: { [blockerId]: 'BLOCKED', [blockedId]: 'UNMATCHED' },
  };
}

/**
 * Real-time notices, sent only after the change is committed.
 * Each user gets the connection as seen from their side, plus a push.
 */
async function announceNew(connectionId, userIds) {
  await Promise.all(
    userIds.map(async (userId) => {
      hub.emitToUsers([userId], 'connection:new', await getConnection(userId, connectionId));
    }),
  );
  await feed.recordConnection({ connectionId, userIds });
  notifications.newConnection({ connectionId, userIds });
}

/** `removed` = { connectionId, userIds, reasons? }; the reason defaults to UNMATCHED. */
function announceRemoved(removed) {
  if (!removed) return;
  for (const userId of removed.userIds) {
    hub.emitToUsers([userId], 'connection:removed', {
      connectionId: removed.connectionId,
      reason: removed.reasons?.[userId] ?? 'UNMATCHED',
    });
  }
  hub.closeConnectionRoom(removed.connectionId);
}

module.exports = {
  listConnections,
  getConnection,
  unmatch,
  endForBlock,
  announceNew,
  announceRemoved,
};
